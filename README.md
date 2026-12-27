# Franca

Franca is a focused rewrite of the [Carla](https://github.com/falkTX/Carla) standalone application for Arch Linux. It keeps Carla’s audio engine and plugin bridges and uses a Rust desktop interface built with Qt 6 and KDE Kirigami.

Use the Rack to arrange effects, edit parameters, and monitor per-plugin input and output levels. Use the Patchbay to connect the rack to your existing PipeWire/JACK graph, including a system-wide virtual microphone. Rack edits and patchbay cable changes support undo and redo.

Press **Alt+1** for the Rack, **Alt+2** for the Patchbay, or **Alt+3** to keep both visible. In the Rack, **Ctrl+F** jumps to a plugin by name and **Enter** cycles through matches without hiding the rest of the chain. In Split view, **Ctrl+F** searches the Patchbay.

Wide rack rows expose Wet and Volume for plugins that support them. Choose **Compact** to fit more plugins on screen. Double-click a row to edit all parameters in either layout.

For JSFX effects with an `@gfx` section, click **Plugin Editor** in the rack or right-click the row and choose **Show Custom UI**. The script draws its own interactive window. Double-click the row for Franca’s standard parameters, including when a script has no graphics or its graphics fail to compile.

Franca reads and writes Carla projects (`.carxp`) and can load Carla presets (`.carxs`). It uses the Carla settings namespace and default JACK client name to carry over plugin search paths, devices, and routes. When a project loads with missing plugins, save a recovered copy under a different name to preserve the original.

Franca hosts native and Wine-bridged plugins. Linux builds retain LV2, VST3, VST2, CLAP, LADSPA, DSSI, JSFX, SF2/SF3, SFZ, and Carla’s internal plugins. Some formats require optional system libraries.

Franca also builds as an LV2 plugin bundle (`franca.lv2`, providing **Franca Rack** and **Franca Patchbay** along with the built-in utility plugins) so you can load Franca chains directly inside a DAW.

Run `make` to build Franca and `franca.lv2` on Linux. See [INSTALL.md](INSTALL.md) for dependencies, installation, Wine helpers, and smoke tests.

Licensed under the [GNU General Public License, version 2 or later](LICENSE).
