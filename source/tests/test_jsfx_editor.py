# SPDX-License-Identifier: GPL-2.0-or-later
"""Run with system Python and PyQt6 after building the Linux backend."""

import os
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "source/frontend"))
from carla_backend import (
    BINARY_NATIVE, CarlaHostDLL, ENGINE_OPTION_PROCESS_MODE,
    ENGINE_OPTION_TRANSPORT_MODE, ENGINE_PROCESS_MODE_CONTINUOUS_RACK,
    ENGINE_TRANSPORT_MODE_INTERNAL, PLUGIN_HAS_CUSTOM_UI, PLUGIN_JSFX,
)


class JsfxEditorTest(unittest.TestCase):
    def test_graphics_input_and_fallback(self):
        os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
        from PyQt6.QtCore import QPoint, Qt
        from PyQt6.QtTest import QTest
        from PyQt6.QtWidgets import QApplication, QScrollArea

        app = QApplication.instance() or QApplication([])
        host = CarlaHostDLL(str(ROOT / "bin/libcarla_standalone2.so"), False)
        host.set_engine_option(ENGINE_OPTION_PROCESS_MODE, ENGINE_PROCESS_MODE_CONTINUOUS_RACK, "")
        host.set_engine_option(ENGINE_OPTION_TRANSPORT_MODE, ENGINE_TRANSPORT_MODE_INTERNAL, "")
        self.assertTrue(host.engine_init("Dummy", "JsfxEditorTest"), host.get_last_error())
        self.addCleanup(host.engine_close)
        audio = """desc:Probe
slider4:0<0,1,1>Gain
@slider
gain = slider4;
@sample
spl0 *= gain;
"""
        graphics = """@gfx 320 180
mouse_cap & 1 ? (slider4 = 1; slider_automate(slider4););
gfx_set(gain, get_host_numchan() == 2, 0, 1);
gfx_rect(0, 0, gfx_w, gfx_h);
"""
        with tempfile.TemporaryDirectory() as directory:
            for i, section in enumerate((graphics, "", "@gfx\nunknown_graphics_function();")):
                path = Path(directory) / f"probe{i}.jsfx"
                path.write_text(audio + section)
                self.assertTrue(host.add_plugin(BINARY_NATIVE, PLUGIN_JSFX, str(path),
                                                path.stem, path.name, 0, None, 0), host.get_last_error())
                self.assertEqual(bool(host.get_plugin_info(i)["hints"] & PLUGIN_HAS_CUSTOM_UI), i == 0)
            host.set_active(0, True)
            host.show_custom_ui(0, True)
            QTest.qWait(120)
            window = next(w for w in app.topLevelWidgets() if isinstance(w, QScrollArea) and w.isVisible())
            canvas = window.widget()
            self.assertEqual(canvas.grab().toImage().pixelColor(20, 20).name(), "#00ff00")
            QTest.mouseClick(canvas, Qt.MouseButton.LeftButton, pos=QPoint(20, 20))
            QTest.qWait(120)
            self.assertEqual(host.get_current_parameter_value(0, 0), 1)
            self.assertEqual(canvas.grab().toImage().pixelColor(20, 20).name(), "#ffff00")
            window.close()
            host.engine_idle()
            host.show_custom_ui(0, True)
            QTest.qWait(80)
            self.assertTrue(host.remove_plugin(0))
            host.engine_idle()
            QTest.qWait(80)
            self.assertFalse(any(isinstance(w, QScrollArea) and w.isVisible() for w in app.topLevelWidgets()))


if __name__ == "__main__":
    unittest.main()
