// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami

Rectangle {
    id: root
    color: Kirigami.Theme.backgroundColor
    required property var controller
    property bool splitMode: false
    property var patchbayView: null
    readonly property bool compactMode: width < 550
    readonly property int meterWidth: compactMode ? Math.min(46, Math.round(width / 8)) : Math.min(160, Math.round(width * 0.14))
    property var rackItems: []
    property var meterItems: []
    property var categories: []
    property int selectedPluginId: -1

    readonly property color accent: Kirigami.Theme.backgroundColor.hslLightness < 0.5 ? "#44d9bd" : "#08796e"
    readonly property int rowHeight: dense.checked ? 42 : Math.max(66, Kirigami.Units.gridUnit * 3)
    readonly property int rowPitch: rowHeight + rackList.spacing
    readonly property bool showMix: width >= 820 && !dense.checked
    readonly property int inset: compactMode ? 5 : 16

    readonly property bool searchFocused: search.activeFocus

    function findPlugin() {
        search.forceActiveFocus();
        search.selectAll();
    }

    function jump(next) {
        const query = search.text.trim().toLowerCase();
        if (!query) return;
        const start = next ? rackItems.findIndex(slot => slot.plugin_id === selectedPluginId) + 1 : 0;
        for (let i = 0; i < rackItems.length; ++i) {
            const slot = rackItems[(start + i) % rackItems.length];
            if (slot.name.toLowerCase().includes(query)) {
                focusPlugin(slot.plugin_id);
                pluginSelected(slot.plugin_id);
                return;
            }
        }
    }

    component MixFader: ColumnLayout {
        id: fader
        required property int pid
        required property int param
        required property string title
        required property bool supported
        spacing: 0
        Layout.preferredWidth: Math.min(172, root.width * 0.15)
        RowLayout {
            Controls.Label { text: fader.title; font: Kirigami.Theme.smallFont; opacity: 0.8 }
            Item { Layout.fillWidth: true }
            Controls.Label {
                font: Kirigami.Theme.smallFont
                text: fader.supported ? Math.round(slider.value * 100) + "%" : "—"
            }
        }
        T.Slider {
            id: slider
            implicitHeight: 24
            hoverEnabled: true
            handle: Rectangle {
                implicitWidth: 14
                implicitHeight: 14
                x: slider.visualPosition * (slider.width - width)
                y: (slider.height - height) / 2
                radius: 7
                visible: slider.enabled
                color: Kirigami.Theme.backgroundColor
                border.width: slider.pressed || slider.hovered || slider.visualFocus ? 3 : 2
                border.color: slider.visualFocus ? Kirigami.Theme.highlightColor : root.accent
            }
            Layout.fillWidth: true
            implicitWidth: 80
            enabled: fader.supported
            background: Rectangle {
                x: slider.handle.width / 2
                y: (slider.height - height) / 2
                width: slider.availableWidth - slider.handle.width
                height: 5
                radius: 3
                color: Qt.alpha(Kirigami.Theme.textColor, 0.14)
                Rectangle {
                    height: parent.height
                    width: slider.visualPosition * parent.width
                    radius: 3
                    color: root.accent
                }
            }
            Accessible.name: fader.title
            to: fader.param === -3 ? 1 : 1.27
            onMoved: root.controller.set_internal_param(fader.pid, fader.param, value)
            Binding {
                target: slider
                property: "value"
                when: !slider.pressed
                restoreMode: Binding.RestoreNone
                value: {
                    if (!fader.visible || !fader.supported) return 0;
                    // Re-read after editor changes, macros and history navigation.
                    const revision = root.controller.plugin_edit_revision;
                    return root.controller.mix_value(fader.pid, fader.param);
                }
            }
        }
    }

    // Drag-to-reorder state
    property int dragSourceIdx: -1
    property int dragTargetIdx: -1
    property bool dragActive: false

    function computeDropIndex(item, mx, my) {
        var pt = item.mapToItem(rackList, mx, my);
        var count = root.rackItems.length;
        if (count <= 0) return -1;
        var idx = Math.floor((pt.y + rackList.contentY - rackList.originY) / rowPitch);
        return Math.max(0, Math.min(count - 1, idx));
    }

    function finishDrag() {
        var src = root.dragSourceIdx;
        var dst = root.dragTargetIdx;
        var wasDragging = root.dragActive;
        root.dragSourceIdx = -1;
        root.dragTargetIdx = -1;
        root.dragActive = false;
        if (wasDragging && src >= 0 && dst >= 0 && src !== dst && src < root.rackItems.length && dst < root.rackItems.length) {
            var srcPid = root.rackItems[src].plugin_id;
            var dstPid = root.rackItems[dst].plugin_id;
            root.controller.move_plugin(srcPid, dstPid);
            root.selectedPluginId = dstPid;
        }
    }

    function cancelDrag() {
        root.dragSourceIdx = -1;
        root.dragTargetIdx = -1;
        root.dragActive = false;
    }

    signal openAddPlugin()
    signal openPluginEdit(int pluginId)
    signal openRenamePlugin(int pluginId, string currentName)
    signal openReplacePlugin(int pluginId)
    signal pluginSelected(int pluginId)

    function focusPlugin(pid) {
        if (pid < 0) return;
        selectedPluginId = pid;
        for (var i = 0; i < rackItems.length; i++) {
            if (rackItems[i].plugin_id === pid) {
                var rowY = rackList.originY + i * rowPitch;
                var viewH = rackList.height;
                var maxY = rackList.originY + Math.max(0, rackList.contentHeight - viewH);
                var targetY = Math.max(rackList.originY, Math.min(maxY, rowY - (viewH - rowHeight) * 0.5));
                if (rowY < rackList.contentY || rowY + rowHeight > rackList.contentY + viewH) {
                    smoothScrollAnim.stop();
                    smoothScrollAnim.to = targetY;
                    smoothScrollAnim.start();
                }
                break;
            }
        }
    }

    function parseRack() {
        try { rackItems = JSON.parse(controller.rack_json); } catch (e) { rackItems = []; }
    }
    function parseMeters() {
        if (!root.visible) return;
        try {
            var m = JSON.parse(controller.meters_json);
            meterItems = m.slots || [];
        } catch (e) {}
    }
    function parseCategories() {
        try { categories = JSON.parse(controller.categories_json); } catch (e) { categories = []; }
    }

    onVisibleChanged: {
        if (visible) parseMeters();
    }

    Component.onCompleted: {
        parseCategories();
        parseRack();
        parseMeters();
    }

    Connections {
        target: root.controller
        function onRack_jsonChanged() { root.parseRack(); }
        function onMeters_jsonChanged() { root.parseMeters(); }
    }

    NumberAnimation {
        id: smoothScrollAnim
        target: rackList
        property: "contentY"
        duration: 180
        easing.type: Easing.OutCubic
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.margins: root.inset
            spacing: root.compactMode ? 2 : 8
            Kirigami.Heading {
                level: 2
                text: qsTr("Rack")
            }
            Controls.Label {
                visible: root.rackItems.length > 0
                text: root.compactMode ? root.rackItems.length
                    : qsTr("%1 of %2 active").arg(root.rackItems.filter(slot => slot.active).length).arg(root.rackItems.length)
                opacity: 0.72
            }
            Item { Layout.fillWidth: true }
            Controls.TextField {
                id: search
                visible: (!root.compactMode || !root.splitMode) && root.rackItems.length > 0
                Layout.preferredWidth: 210
                Layout.minimumWidth: 80
                placeholderText: root.splitMode ? qsTr("Find plugin") : qsTr("Find plugin  ·  Ctrl+F")
                onTextEdited: root.jump(false)
                onVisibleChanged: if (!visible) clear()
                onAccepted: root.jump(true)
                Keys.onEscapePressed: { clear(); root.forceActiveFocus(); }
                Controls.ToolTip.visible: activeFocus && text.trim().length > 0
                    && !root.rackItems.some(slot => slot.name.toLowerCase().includes(text.trim().toLowerCase()))
                Controls.ToolTip.text: qsTr("No matching plugins")
            }
            Controls.ToolButton {
                id: dense
                text: root.compactMode ? qsTr("Compact rows") : qsTr("Compact")
                icon.name: "view-list-text"
                display: root.compactMode ? Controls.AbstractButton.IconOnly : Controls.AbstractButton.TextBesideIcon
                checkable: true
                Controls.ToolTip.visible: hovered
                Controls.ToolTip.text: text
            }
            Controls.ToolButton {
                visible: root.splitMode
                icon.name: "view-preview"
                checkable: true
                checked: root.controller.split_minimap_dock !== 0
                onClicked: root.controller.apply_split_minimap_dock(checked ? 2 : 0)
                Controls.ToolTip.visible: hovered
                Controls.ToolTip.text: qsTr("Toggle docked minimap")
            }
            Controls.ToolButton {
                visible: root.splitMode
                icon.name: "list-add"
                enabled: root.controller.engine_running
                onClicked: root.openAddPlugin()
                Controls.ToolTip.visible: hovered
                Controls.ToolTip.text: qsTr("Add Plugin (Ctrl+P)")
            }
        }

        // Optional top-docked Patchbay Minimap in Split View
        Minimap {
            visible: root.splitMode && root.patchbayView !== null && root.controller.split_minimap_dock === 1
            Layout.fillWidth: true
            Layout.preferredHeight: 120
            Layout.margins: 4
            showDockControls: true
            dockMode: 1
            sceneData: root.patchbayView ? root.patchbayView.sceneData : ({ canvas_width: 3100, canvas_height: 2400, boxes: [], connections: [] })
            panX: root.patchbayView ? root.patchbayView.panX : 1550
            panY: root.patchbayView ? root.patchbayView.panY : 1200
            zoom: root.patchbayView ? root.patchbayView.zoom : 1.0
            viewportW: root.patchbayView ? root.patchbayView.canvasViewportW : 800
            viewportH: root.patchbayView ? root.patchbayView.canvasViewportH : 600
            onPanRequested: function(sx, sy) {
                if (root.patchbayView) {
                    root.patchbayView.panX = sx;
                    root.patchbayView.panY = sy;
                }
            }
            onDockModeRequested: function(mode) { root.controller.apply_split_minimap_dock(mode); }
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Empty state placeholder
            Kirigami.PlaceholderMessage {
                anchors.centerIn: parent
                width: parent.width - 32
                visible: root.rackItems.length === 0
                text: root.controller.engine_running ? qsTr("Your rack is empty") : qsTr("Audio is stopped")
                explanation: root.controller.engine_running
                    ? qsTr("Add a plugin with Ctrl+P or drop a project here.")
                    : qsTr("Start the engine to load a project or add plugins.")
                icon.source: "qrc:/franca.png"
                helpfulAction: Kirigami.Action {
                    text: root.controller.engine_running ? qsTr("Add Plugin…") : qsTr("Start Audio")
                    icon.name: root.controller.engine_running ? "list-add" : "media-playback-start"
                    onTriggered: root.controller.engine_running ? root.openAddPlugin() : root.controller.start_engine()
                }
            }

            Controls.ScrollView {
                anchors.fill: parent
                anchors.leftMargin: root.inset
                anchors.rightMargin: root.inset
                visible: root.rackItems.length > 0
                clip: true

                ListView {
                    id: rackList
                    model: root.rackItems
                    spacing: dense.checked ? 2 : 6
                    clip: true
                    interactive: root.dragSourceIdx < 0
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Item {
                        id: rowItem
                        required property var modelData
                        required property int index

                        readonly property int pid: modelData.plugin_id
                        readonly property bool isActive: !!modelData.active
                        readonly property bool isSelected: root.selectedPluginId === pid
                        readonly property bool isUnavailable: !!modelData.unavailable_error
                        readonly property bool isDraggingThis: root.dragActive && root.dragSourceIdx === rowItem.index
                        readonly property var meter: (index < root.meterItems.length) ? root.meterItems[index] : null
                        readonly property string catColor: modelData.category_color || ""

                        width: ListView.view.width
                        height: root.rowHeight
                        opacity: isDraggingThis ? 0.55 : 1.0

                        Rectangle {
                            anchors.fill: parent
                            radius: 7
                            color: rowItem.isSelected ? Qt.alpha(Kirigami.Theme.highlightColor, 0.14)
                                : Qt.alpha(Kirigami.Theme.textColor, rowMouse.containsMouse ? 0.075 : 0.035)
                            border.color: rowItem.isSelected ? Kirigami.Theme.highlightColor : Qt.alpha(Kirigami.Theme.textColor, 0.12)
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 4
                            radius: 2
                            height: parent.height - 16
                            visible: rowItem.catColor.length > 0
                            color: rowItem.isActive ? (rowItem.catColor || "transparent") : Kirigami.Theme.disabledTextColor
                        }

                        // Drop indicator line during drag-to-reorder
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 3
                            color: Kirigami.Theme.highlightColor
                            z: 20
                            visible: root.dragActive && root.dragSourceIdx >= 0 && root.dragTargetIdx === rowItem.index && root.dragSourceIdx !== rowItem.index
                            y: root.dragTargetIdx > root.dragSourceIdx ? parent.height - 2 : 0
                        }

                        // Click, Double-click & Right-click handler (drag-to-reorder is restricted to the grip handle)
                        MouseArea {
                            id: rowMouse
                            hoverEnabled: true
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton

                            onPressed: function(mouse) {
                                root.selectedPluginId = rowItem.pid;
                            }
                            onClicked: function(mouse) {
                                root.selectedPluginId = rowItem.pid;
                                root.pluginSelected(rowItem.pid);
                                if (mouse.button === Qt.RightButton) {
                                    ctxMenu.openFor(rowItem.modelData, rowItem.index);
                                }
                            }
                            onDoubleClicked: function(mouse) {
                                if (mouse.button === Qt.LeftButton && !rowItem.isUnavailable) {
                                    root.openPluginEdit(rowItem.pid);
                                }
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: root.compactMode ? 8 : 11
                            anchors.rightMargin: root.compactMode ? 6 : 8
                            spacing: root.compactMode ? 2 : 6

                            // Drag handle
                            Item {
                                Layout.preferredWidth: root.compactMode ? 16 : 20
                                Layout.fillHeight: true

                                Controls.Label {
                                    id: gripLabel
                                    anchors.centerIn: parent
                                    text: "⠿"
                                    color: rowItem.isActive ? Kirigami.Theme.textColor : Kirigami.Theme.disabledTextColor
                                    opacity: gripMouse.containsMouse ? 0.95 : (rowItem.isActive ? 0.6 : 0.35)
                                    font.pixelSize: 16
                                }

                                Controls.ToolTip.visible: gripMouse.containsMouse && !root.dragActive
                                Controls.ToolTip.text: qsTr("Drag to reorder")

                                MouseArea {
                                    id: gripMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    preventStealing: true
                                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                    onPressed: {
                                        root.selectedPluginId = rowItem.pid;
                                        if (root.rackItems.length > 1) {
                                            root.dragSourceIdx = rowItem.index;
                                            root.dragTargetIdx = rowItem.index;
                                            root.dragActive = true;
                                        }
                                    }
                                    onPositionChanged: function(mouse) {
                                        if (!pressed || root.dragSourceIdx !== rowItem.index) return;
                                        root.dragTargetIdx = root.computeDropIndex(gripMouse, mouse.x, mouse.y);
                                    }
                                    onReleased: {
                                        if (root.dragSourceIdx === rowItem.index) {
                                            root.finishDrag();
                                        }
                                    }
                                    onCanceled: {
                                        if (root.dragSourceIdx === rowItem.index) {
                                            root.cancelDrag();
                                        }
                                    }
                                }
                            }

                            Controls.Label {
                                visible: !root.compactMode
                                Layout.preferredWidth: 28
                                text: String(rowItem.index + 1).padStart(2, "0")
                                opacity: 0.6
                            }
                            Controls.ToolButton {
                                icon.name: "system-shutdown"
                                checkable: true
                                checked: rowItem.isActive
                                icon.color: rowItem.isActive
                                    ? root.accent
                                    : Kirigami.Theme.disabledTextColor
                                enabled: !rowItem.isUnavailable
                                text: rowItem.isActive ? qsTr("Bypass effect") : qsTr("Enable effect")
                                display: Controls.AbstractButton.IconOnly
                                onClicked: root.controller.set_plugin_active(rowItem.pid, !rowItem.isActive)
                                Controls.ToolTip.visible: hovered
                                Controls.ToolTip.text: text
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                Layout.preferredWidth: 240
                                spacing: 2
                                Controls.Label {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    text: rowItem.modelData.name
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.bold: rowItem.isActive || rowItem.isSelected
                                    color: rowItem.isUnavailable ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor
                                    opacity: rowItem.isActive || rowItem.isUnavailable ? 1 : 0.6
                                    Controls.ToolTip.visible: nameHover.hovered
                                    Controls.ToolTip.text: text + " [" + rowItem.modelData.format + "]"
                                        + (rowItem.isUnavailable ? "\n" + rowItem.modelData.unavailable_error : "")
                                    HoverHandler { id: nameHover }
                                }
                                Controls.Label {
                                    visible: !dense.checked
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    elide: Text.ElideRight
                                    font: Kirigami.Theme.smallFont
                                    opacity: 0.75
                                    text: rowItem.isUnavailable ? qsTr("Unavailable")
                                        : (rowItem.isActive ? "" : qsTr("Bypassed") + "  ·  ") + rowItem.modelData.format
                                    color: rowItem.isUnavailable ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.textColor
                                }
                            }

                            MixFader {
                                visible: root.showMix
                                pid: rowItem.pid
                                param: -3
                                title: qsTr("Wet")
                                supported: !!rowItem.modelData.can_drywet && !rowItem.isUnavailable
                            }
                            MixFader {
                                visible: root.showMix
                                Layout.leftMargin: 14
                                Layout.rightMargin: 14
                                pid: rowItem.pid
                                param: -4
                                title: qsTr("Volume")
                                supported: !!rowItem.modelData.can_volume && !rowItem.isUnavailable
                            }

                            // Repeated-clip warning
                            ClipWarning {
                                active: rowItem.meter ? !!rowItem.meter.clip_warning : false
                                onDismissed: root.controller.dismiss_clip_warning(rowItem.pid)
                            }

                            ColumnLayout {
                                visible: !root.compactMode
                                spacing: 2
                                Controls.Label { text: qsTr("IN"); font: Kirigami.Theme.smallFont; opacity: 0.7 }
                                Controls.Label { text: qsTr("OUT"); font: Kirigami.Theme.smallFont; opacity: 0.7 }
                            }
                            // Input and output peak meters
                            ColumnLayout {
                                spacing: 3
                                opacity: rowItem.isActive ? 1.0 : 0.35
                                PeakMeter {
                                    Layout.preferredWidth: root.meterWidth
                                    Layout.preferredHeight: 12
                                    channels: rowItem.modelData.in_channels || 0
                                    baseColor: "#4ADE80"
                                    levelL: rowItem.meter ? rowItem.meter.in_l : 0.0
                                    levelR: rowItem.meter ? rowItem.meter.in_r : 0.0
                                    clipL: rowItem.meter ? !!rowItem.meter.in_clip_l : false
                                    clipR: rowItem.meter ? !!rowItem.meter.in_clip_r : false
                                    tooltipText: qsTr("Input level")
                                }
                                PeakMeter {
                                    Layout.preferredWidth: root.meterWidth
                                    Layout.preferredHeight: 12
                                    channels: rowItem.modelData.out_channels || 0
                                    baseColor: "#38BDF8"
                                    levelL: rowItem.meter ? rowItem.meter.out_l : 0.0
                                    levelR: rowItem.meter ? rowItem.meter.out_r : 0.0
                                    clipL: rowItem.meter ? !!rowItem.meter.out_clip_l : false
                                    clipR: rowItem.meter ? !!rowItem.meter.out_clip_r : false
                                    tooltipText: qsTr("Output level")
                                }
                            }
                            // Editor, parameters and plugin menu
                            Controls.ToolButton {
                                visible: root.width >= 360
                                icon.name: "window-new"
                                enabled: !!rowItem.modelData.has_custom_ui && !rowItem.isUnavailable
                                checkable: true
                                checked: !!rowItem.modelData.custom_ui_visible
                                opacity: rowItem.isActive ? 1.0 : 0.45
                                onClicked: root.controller.toggle_custom_ui(rowItem.pid)
                                Controls.ToolTip.visible: hovered
                                Controls.ToolTip.text: rowItem.modelData.custom_ui_failed
                                    ? qsTr("Editor failed. See Logs for details.")
                                    : qsTr("Plugin Editor")
                            }

                            Controls.ToolButton {
                                visible: root.width >= 310
                                icon.name: "view-media-equalizer"
                                enabled: !rowItem.isUnavailable
                                opacity: rowItem.isActive ? 1.0 : 0.45
                                onClicked: root.openPluginEdit(rowItem.pid)
                                Controls.ToolTip.visible: hovered
                                Controls.ToolTip.text: qsTr("Parameters")
                            }

                            Controls.ToolButton {
                                icon.name: "application-menu"
                                opacity: rowItem.isActive ? 1.0 : 0.45
                                onClicked: ctxMenu.openFor(rowItem.modelData, rowItem.index)
                                Controls.ToolTip.visible: hovered
                                Controls.ToolTip.text: qsTr("Plugin actions")
                            }
                        }
                    }
                }
            }
        }

        // Optional bottom-docked Patchbay Minimap in Split View
        Minimap {
            visible: root.splitMode && root.patchbayView !== null && root.controller.split_minimap_dock === 2
            Layout.fillWidth: true
            Layout.preferredHeight: 120
            Layout.margins: 4
            showDockControls: true
            dockMode: 2
            sceneData: root.patchbayView ? root.patchbayView.sceneData : ({ canvas_width: 3100, canvas_height: 2400, boxes: [], connections: [] })
            panX: root.patchbayView ? root.patchbayView.panX : 1550
            panY: root.patchbayView ? root.patchbayView.panY : 1200
            zoom: root.patchbayView ? root.patchbayView.zoom : 1.0
            viewportW: root.patchbayView ? root.patchbayView.canvasViewportW : 800
            viewportH: root.patchbayView ? root.patchbayView.canvasViewportH : 600
            onPanRequested: function(sx, sy) {
                if (root.patchbayView) {
                    root.patchbayView.panX = sx;
                    root.patchbayView.panY = sy;
                }
            }
            onDockModeRequested: function(mode) { root.controller.apply_split_minimap_dock(mode); }
        }
    }

    // Native KDE Plugin Context Menu
    Controls.Menu {
        id: ctxMenu
        property var targetSlot: null
        property int targetIdx: -1

        function openFor(slot, idx) {
            targetSlot = slot;
            targetIdx = idx;
            popup();
        }

        Controls.MenuItem {
            text: (ctxMenu.targetSlot && ctxMenu.targetSlot.active) ? qsTr("Bypass") : qsTr("Enable")
            enabled: ctxMenu.targetSlot && !ctxMenu.targetSlot.unavailable_error
            onTriggered: root.controller.set_plugin_active(ctxMenu.targetSlot.plugin_id, !ctxMenu.targetSlot.active)
        }
        Controls.MenuSeparator {}
        Controls.MenuItem {
            text: qsTr("Move Up")
            icon.name: "go-up"
            enabled: ctxMenu.targetIdx > 0
            onTriggered: root.controller.move_plugin(ctxMenu.targetSlot.plugin_id, root.rackItems[ctxMenu.targetIdx - 1].plugin_id)
        }
        Controls.MenuItem {
            text: qsTr("Move Down")
            icon.name: "go-down"
            enabled: ctxMenu.targetIdx >= 0 && ctxMenu.targetIdx + 1 < root.rackItems.length
            onTriggered: root.controller.move_plugin(ctxMenu.targetSlot.plugin_id, root.rackItems[ctxMenu.targetIdx + 1].plugin_id)
        }
        Controls.MenuSeparator {}

        // Set Category submenu with color swatches
        Controls.Menu {
            title: qsTr("Set Category")
            icon.name: "color-management"
            Repeater {
                model: root.categories
                delegate: Controls.MenuItem {
                    required property var modelData
                    checkable: true
                    checked: ctxMenu.targetSlot && ctxMenu.targetSlot.category === modelData.id
                    text: modelData.label
                    contentItem: RowLayout {
                        spacing: 8
                        Rectangle {
                            width: 12
                            height: 12
                            radius: 2
                            color: modelData.color.length > 0 ? modelData.color : "transparent"
                            border.width: 1
                            border.color: modelData.color.length > 0 ? Qt.rgba(0, 0, 0, 0.35) : Kirigami.Theme.disabledTextColor
                        }
                        Controls.Label {
                            text: (ctxMenu.targetSlot && ctxMenu.targetSlot.category === modelData.id ? "✓ " : "") + modelData.label
                            Layout.fillWidth: true
                        }
                    }
                    onTriggered: root.controller.set_plugin_category(ctxMenu.targetSlot.plugin_id, modelData.id)
                }
            }
        }

        Controls.MenuSeparator {}
        Controls.MenuItem {
            text: qsTr("Reset Parameters")
            icon.name: "edit-undo"
            enabled: ctxMenu.targetSlot && !ctxMenu.targetSlot.unavailable_error
            onTriggered: root.controller.reset_parameters(ctxMenu.targetSlot.plugin_id)
        }
        Controls.MenuItem {
            text: qsTr("Randomize Parameters")
            enabled: ctxMenu.targetSlot && !ctxMenu.targetSlot.unavailable_error
            onTriggered: root.controller.randomize_parameters(ctxMenu.targetSlot.plugin_id)
        }
        Controls.MenuSeparator {}
        Controls.MenuItem {
            text: qsTr("Edit Parameters")
            icon.name: "view-media-equalizer"
            enabled: ctxMenu.targetSlot && !ctxMenu.targetSlot.unavailable_error
            onTriggered: root.openPluginEdit(ctxMenu.targetSlot.plugin_id)
        }
        Controls.MenuItem {
            text: (ctxMenu.targetSlot && ctxMenu.targetSlot.custom_ui_visible) ? qsTr("Hide Custom UI") : qsTr("Show Custom UI")
            icon.name: "window-new"
            enabled: ctxMenu.targetSlot && ctxMenu.targetSlot.has_custom_ui && !ctxMenu.targetSlot.unavailable_error
            onTriggered: root.controller.toggle_custom_ui(ctxMenu.targetSlot.plugin_id)
        }
        Controls.MenuSeparator {}
        Controls.MenuItem {
            text: qsTr("Clone")
            icon.name: "edit-copy"
            onTriggered: root.controller.clone_plugin(ctxMenu.targetSlot.plugin_id)
        }
        Controls.MenuItem {
            text: qsTr("Rename…")
            icon.name: "edit-rename"
            onTriggered: root.openRenamePlugin(ctxMenu.targetSlot.plugin_id, ctxMenu.targetSlot.name)
        }
        Controls.MenuItem {
            text: qsTr("Replace…")
            icon.name: "document-swap"
            onTriggered: root.openReplacePlugin(ctxMenu.targetSlot.plugin_id)
        }
        Controls.MenuItem {
            text: qsTr("Remove")
            icon.name: "edit-delete"
            onTriggered: root.controller.remove_plugin(ctxMenu.targetSlot.plugin_id)
        }
        Controls.MenuSeparator { visible: root.controller.export_lv2_enabled }
        Controls.MenuItem {
            visible: root.controller.export_lv2_enabled
            text: qsTr("Export as LV2…")
            onTriggered: root.controller.export_plugin_lv2(ctxMenu.targetSlot.plugin_id)
        }
        Controls.MenuSeparator {}
        Controls.MenuItem {
            text: qsTr("Find in Patchbay")
            icon.name: "edit-find"
            onTriggered: root.controller.find_plugin_in_patchbay(ctxMenu.targetSlot.plugin_id)
        }
    }
}
