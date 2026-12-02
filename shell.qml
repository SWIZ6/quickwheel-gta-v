import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

ShellRoot {
    id: root

    PanelWindow {
        id: overlay
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        WlrLayershell.namespace: "gta-wheel"
        BackgroundEffect.blurRegion: Region { item: backdrop }

        property int hoveredIndex: 0
        property string searchQuery: ""
        property var recentIds: []
        property var displayApps: []

        // Wheel geometry (edit outerR / innerR to adjust wheel size and thickness)
        property real outerR: 320
        property real innerR: 205
        readonly property real midR: (outerR + innerR) / 2
        onOuterRChanged: wheelCanvas.requestPaint()
        onInnerRChanged: wheelCanvas.requestPaint()

        FileView {
            id: recentFile
            path: Quickshell.env("HOME") + "/.cache/gta-wheel/recent.json"
            blockWrites: true
            printErrors: false
            onLoaded: {
                try {
                    var parsed = JSON.parse(text());
                    if (Array.isArray(parsed)) overlay.recentIds = parsed;
                } catch (e) {}
                overlay.rebuildList();
            }
            onLoadFailed: overlay.rebuildList()
        }

        // Debounce DesktopEntries streaming updates
        Timer {
            id: refreshDebounce
            interval: 100
            onTriggered: overlay.rebuildList()
        }

        Connections {
            target: DesktopEntries.applications
            function onValuesChanged() { refreshDebounce.restart(); }
        }

        function containsApp(arr, app) {
            for (var k = 0; k < arr.length; k++) {
                if (arr[k].id === app.id) return true;
            }
            return false;
        }

        function rebuildList() {
            var all = DesktopEntries.applications.values;
            var q = searchQuery.trim().toLowerCase();
            var list = [];

            if (q === "") {
                // 1. Fill from recent apps first
                for (var r = 0; r < recentIds.length && list.length < 8; r++) {
                    var recApp = DesktopEntries.byId(recentIds[r]);
                    if (recApp && !recApp.noDisplay && !containsApp(list, recApp)) {
                        list.push(recApp);
                    }
                }
                // 2. Fill remaining slots with installed apps
                for (var i = 0; i < all.length && list.length < 8; i++) {
                    var app = all[i];
                    if (!app || app.noDisplay) continue;
                    if (!containsApp(list, app)) list.push(app);
                }
            } else {
                for (var j = 0; j < all.length && list.length < 8; j++) {
                    var m = all[j];
                    if (!m || m.noDisplay) continue;
                    var nameMatch = m.name && m.name.toLowerCase().indexOf(q) !== -1;
                    var genMatch = m.genericName && m.genericName.toLowerCase().indexOf(q) !== -1;
                    var commentMatch = m.comment && m.comment.toLowerCase().indexOf(q) !== -1;
                    var idMatch = m.id && m.id.toLowerCase().indexOf(q) !== -1;
                    if (nameMatch || genMatch || commentMatch || idMatch) {
                        if (!containsApp(list, m)) list.push(m);
                    }
                }
            }
            displayApps = list;
            if (displayApps.length > 0 && hoveredIndex >= displayApps.length) {
                hoveredIndex = 0;
            }
            wheelCanvas.requestPaint();
        }

        function launchSelected() {
            if (displayApps.length > 0 && hoveredIndex >= 0 && hoveredIndex < displayApps.length) {
                var chosen = displayApps[hoveredIndex];
                if (chosen) {
                    var updated = [chosen.id];
                    for (var i = 0; i < recentIds.length && updated.length < 8; i++) {
                        if (recentIds[i] !== chosen.id) updated.push(recentIds[i]);
                    }
                    recentFile.setText(JSON.stringify(updated, null, 2));

                    try {
                        if (chosen.runInTerminal) {
                            var appArgs = [];
                            if (chosen.command && chosen.command.length > 0) {
                                for (var c = 0; c < chosen.command.length; c++) {
                                    appArgs.push(chosen.command[c]);
                                }
                            } else if (chosen.execString) {
                                var cleaned = chosen.execString.replace(/%[a-zA-Z]/g, "").trim();
                                appArgs = cleaned.split(/\s+/);
                            } else {
                                appArgs = [chosen.id];
                            }

                            var userTerm = Quickshell.env("TERMINAL");
                            if (userTerm && userTerm.trim() !== "") {
                                Quickshell.execDetached([userTerm.trim(), "-e"].concat(appArgs));
                            } else {
                                Quickshell.execDetached([
                                    "sh", "-c",
                                    'TERM_BIN="$(command -v kitty || command -v alacritty || command -v foot || command -v wezterm || echo xterm)"; exec "$TERM_BIN" -e "$@"',
                                    "sh"
                                ].concat(appArgs));
                            }
                        } else {
                            chosen.execute();
                        }
                    } catch (err) {
                        console.warn("Error launching application:", err);
                    }
                }
            }
            Qt.quit();
        }

        Component.onCompleted: {
            rebuildList();
            searchInput.forceActiveFocus();
        }

        // Full-screen translucent dark backdrop (blurred by Hyprland / BackgroundEffect)
        Rectangle {
            id: backdrop
            anchors.fill: parent
            color: Qt.rgba(4/255, 8/255, 14/255, 0.36)
        }

        // Full-screen angle mouse tracker (tracks anywhere across the screen, including inner circle)
        MouseArea {
            id: wheelTracker
            anchors.fill: parent
            hoverEnabled: true

            onPositionChanged: (mouse) => {
                var dx = mouse.x - (width / 2);
                var dy = mouse.y - (height / 2);
                var dist = Math.sqrt(dx * dx + dy * dy);
                if (dist > 3) {
                    var angle = (Math.atan2(dy, dx) * 180 / Math.PI + 90 + 22.5 + 360) % 360;
                    var sector = Math.floor(angle / 45);
                    if (sector !== overlay.hoveredIndex) {
                        overlay.hoveredIndex = sector;
                        wheelCanvas.requestPaint();
                    }
                }
            }

            onClicked: (mouse) => {
                var dx = mouse.x - (width / 2);
                var dy = mouse.y - (height / 2);
                var dist = Math.sqrt(dx * dx + dy * dy);
                if (dist > overlay.outerR + 10) {
                    Qt.quit();
                } else if (dist >= overlay.innerR) {
                    var angle = (Math.atan2(dy, dx) * 180 / Math.PI + 90 + 22.5 + 360) % 360;
                    var sector = Math.floor(angle / 45);
                    overlay.hoveredIndex = sector;
                    overlay.launchSelected();
                }
            }
        }

        // Centered GTA 5 Wheel Container
        Item {
            id: wheelContainer
            width: (overlay.outerR + 30) * 2
            height: (overlay.outerR + 30) * 2
            anchors.centerIn: parent

            Canvas {
                id: wheelCanvas
                anchors.fill: parent

                onPaint: {
                    var ctx = getContext("2d");
                    ctx.reset();
                    var cx = width / 2;
                    var cy = height / 2;
                    var outerR = overlay.outerR;
                    var innerR = overlay.innerR;
                    var gapDeg = 1.4;
                    var halfSpan = (45.0 - gapDeg) / 2.0;

                    // Subtle circular guide lines (GTA 5 HUD compass style)
                    ctx.beginPath();
                    ctx.arc(cx, cy, outerR, 0, Math.PI * 2, false);
                    ctx.lineWidth = 1;
                    ctx.strokeStyle = "rgba(255, 255, 255, 0.08)";
                    ctx.stroke();

                    ctx.beginPath();
                    ctx.arc(cx, cy, innerR, 0, Math.PI * 2, false);
                    ctx.lineWidth = 1;
                    ctx.strokeStyle = "rgba(255, 255, 255, 0.08)";
                    ctx.stroke();

                    // 8 Radial Pie Wedges with clean gaps
                    for (var i = 0; i < 8; i++) {
                        var centerDeg = -90 + i * 45;
                        var startRad = (centerDeg - halfSpan) * Math.PI / 180;
                        var endRad = (centerDeg + halfSpan) * Math.PI / 180;
                        var isSelected = (i === overlay.hoveredIndex);

                        ctx.beginPath();
                        ctx.arc(cx, cy, outerR, startRad, endRad, false);
                        ctx.arc(cx, cy, innerR, endRad, startRad, true);
                        ctx.closePath();

                        if (isSelected) {
                            var grad = ctx.createRadialGradient(cx, cy, innerR, cx, cy, outerR);
                            grad.addColorStop(0, "rgba(42, 105, 148, 0.38)");
                            grad.addColorStop(0.5, "rgba(68, 150, 205, 0.52)");
                            grad.addColorStop(1, "rgba(86, 180, 233, 0.72)");
                            ctx.fillStyle = grad;
                        } else {
                            ctx.fillStyle = "rgba(10, 15, 22, 0.74)";
                        }
                        ctx.fill();

                        // 4px outer arc border on each wedge
                        ctx.beginPath();
                        ctx.arc(cx, cy, outerR, startRad, endRad, false);
                        ctx.lineWidth = 7;
                        ctx.strokeStyle = isSelected ? "#56b4e9" : "rgb(47, 39, 38)";
                        ctx.stroke();
                    }
                }
                Component.onCompleted: requestPaint()
            }

            // 8 Radial Slot Delegates (Icon + Software Name beneath)
            Repeater {
                model: 8
                delegate: Item {
                    width: 90
                    height: 68
                    property real angleRad: (-90 + index * 45) * Math.PI / 180
                    property bool isSelected: index === overlay.hoveredIndex
                    property var appItem: index < overlay.displayApps.length ? overlay.displayApps[index] : null

                    // Positioned at middle radius
                    x: (wheelContainer.width / 2) + Math.cos(angleRad) * overlay.midR - (width / 2)
                    y: (wheelContainer.height / 2) + Math.sin(angleRad) * overlay.midR - (height / 2)
                    scale: isSelected ? 1.15 : 1.0
                    Behavior on scale {
                        NumberAnimation {
                            duration: 120
                            easing.type: Easing.OutCubic
                        }
                    }

                    Column {
                        anchors.centerIn: parent
                        width: parent.width
                        spacing: 3

                        Item {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 40
                            height: 40

                            IconImage {
                                id: appIcon
                                anchors.fill: parent
                                source: appItem && appItem.icon ? Quickshell.iconPath(appItem.icon, true) : ""
                                visible: source !== "" && status === Image.Ready
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: "#1c2530"
                                border.color: "#56b4e9"
                                border.width: 1
                                visible: appItem !== null && (!appIcon.visible || appIcon.status !== Image.Ready)
                                Text {
                                    anchors.centerIn: parent
                                    text: appItem ? appItem.name.charAt(0).toUpperCase() : ""
                                    color: "white"
                                    font.bold: true
                                    font.pixelSize: 16
                                }
                            }
                        }

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: appItem ? appItem.name : ""
                            color: "#ffffff"
                            font.pixelSize: 11
                            font.bold: true
                            style: Text.Outline
                            styleColor: Qt.rgba(0, 0, 0, 0.85)
                            visible: appItem !== null
                        }
                    }
                }
            }

            // Center Hub (App Info + Search Bar inside hollow center)
            Column {
                anchors.centerIn: parent
                width: 260
                spacing: 6

                property var activeApp: (overlay.hoveredIndex >= 0 && overlay.hoveredIndex < overlay.displayApps.length)
                    ? overlay.displayApps[overlay.hoveredIndex] : null

                // App Name (bold white text)
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: parent.activeApp
                        ? parent.activeApp.name
                        : (overlay.displayApps.length === 0 ? "No Apps Found" : "Empty Slot")
                    color: "#ffffff"
                    font.pixelSize: 22
                    font.bold: true
                    font.letterSpacing: 0.5
                }

                // App Info / GenericName (smaller light gray text)
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: parent.activeApp
                        ? (parent.activeApp.genericName || parent.activeApp.comment || "Application")
                        : (overlay.displayApps.length === 0 ? "Try another search" : "")
                    color: "#8fa3b8"
                    font.pixelSize: 13
                    font.weight: Font.Medium
                }

                Item { width: 1; height: 6 }

                // Dark pill-shaped TextInput search bar
                Rectangle {
                    width: 200
                    height: 36
                    radius: 18
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: Qt.rgba(10/255, 14/255, 20/255, 0.85)
                    border.color: "#56b4e9"
                    border.width: 1.5

                    TextInput {
                        id: searchInput
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        verticalAlignment: TextInput.AlignVCenter
                        horizontalAlignment: TextInput.AlignHCenter
                        color: "#ffffff"
                        font.pixelSize: 13
                        font.bold: true
                        clip: true
                        focus: true
                        selectByMouse: true

                        onTextChanged: {
                            overlay.searchQuery = text;
                            overlay.rebuildList();
                            overlay.hoveredIndex = 0;
                            wheelCanvas.requestPaint();
                        }

                        function stepSelection(delta) {
                            var count = overlay.displayApps.length;
                            var maxSlots = count > 0 ? Math.min(8, count) : 8;
                            overlay.hoveredIndex = (overlay.hoveredIndex + delta + maxSlots) % maxSlots;
                            wheelCanvas.requestPaint();
                        }

                        Keys.onEscapePressed: (event) => {
                            Qt.quit();
                            event.accepted = true;
                        }
                        Keys.onReturnPressed: (event) => {
                            overlay.launchSelected();
                            event.accepted = true;
                        }
                        Keys.onEnterPressed: (event) => {
                            overlay.launchSelected();
                            event.accepted = true;
                        }
                        Keys.onTabPressed: (event) => {
                            stepSelection(1);
                            event.accepted = true;
                        }
                        Keys.onBacktabPressed: (event) => {
                            stepSelection(-1);
                            event.accepted = true;
                        }
                        Keys.onRightPressed: (event) => {
                            stepSelection(1);
                            event.accepted = true;
                        }
                        Keys.onLeftPressed: (event) => {
                            stepSelection(-1);
                            event.accepted = true;
                        }
                        Keys.onUpPressed: (event) => {
                            overlay.hoveredIndex = 0;
                            wheelCanvas.requestPaint();
                            event.accepted = true;
                        }
                        Keys.onDownPressed: (event) => {
                            overlay.hoveredIndex = 4;
                            wheelCanvas.requestPaint();
                            event.accepted = true;
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        text: "Search apps..."
                        color: "#728394"
                        font.pixelSize: 12
                        visible: searchInput.text === ""
                    }
                }
            }
        }
    }
}
