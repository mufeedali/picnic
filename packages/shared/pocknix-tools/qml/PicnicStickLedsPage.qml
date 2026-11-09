// SPDX-License-Identifier: GPL-2.0-or-later
// Picnic: the stick LED rings, through picnic-leds (pocknix-decky). Off the rail without it.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import Pocknix.Ui

TabPage {
    id: page
    property var app
    title: qsTr("Stick LEDs")
    icon: "input-gamepad-symbolic"
    available: hasRings

    property bool hasRings: false
    property bool loaded: false
    property var leds: ({ enabled: false, linked: true, sides: true, sidesAvailable: false,
                          left: { r: 0, g: 0, b: 0, brightness: 0 },
                          right: { r: 0, g: 0, b: 0, brightness: 0 } })
    // What the switches show: the last value asked for while it is still being written.
    property var wanted: ({})
    readonly property bool ledsOn: shown("enabled")
    readonly property bool linked: shown("linked")
    // The stick the colour and brightness below are for, while the sticks are apart.
    property string side: "left"
    readonly property var edited: linked ? leds.left : leds[side]
    readonly property color colour: Qt.rgba(edited.r / 255, edited.g / 255, edited.b / 255, 1)
    readonly property var presets: ["#ffffff", "#ff2020", "#ff8000", "#ffd000", "#20ff40", "#00c0ff",
                                    "#2040ff", "#a020ff", "#ff40c0"]
    // picnic-leds read-modify-writes led.json, so two writes at once can lose one.
    property var queue: []
    property bool jumped: false

    function shown(key) {
        return key in wanted ? wanted[key] : !!leds[key]
    }
    function parse(out) {
        try {
            const s = JSON.parse(out)
            return s && s.left && s.right ? s : null
        } catch (e) {
            return null
        }
    }
    function refresh() {
        if (!statusJob.running && !writeJob.running && !queue.length)
            statusJob.start(["picnic-leds", "status"])
    }
    function set(args) {
        queue = queue.concat([args])
        next()
    }
    function flip(key, cmd) {
        const w = Object.assign({}, wanted)
        w[key] = !shown(key)
        wanted = w
        set(cmd(w[key]))
    }
    function target() {
        return linked ? [] : [side]
    }
    function pick(c) {
        set(["colour", c.toString().slice(1, 7)].concat(target()))
    }
    function next() {
        if (writeJob.running || !queue.length)
            return
        writeJob.args = queue[0]
        queue = queue.slice(1)
        writeJob.start(["pkexec", "/usr/bin/picnic-leds"].concat(writeJob.args))
    }

    // pocknix-tools --leds (the quick setting's long press) opens here once the rings are known.
    onAvailableChanged: {
        if (available && !jumped && Host.arguments.indexOf("--leds") >= 0) {
            jumped = true
            Qt.callLater(() => app.currentIndex = app.tabPages.indexOf(page))
        }
    }
    // Another writer (the quick setting, Pocknix Control) may have changed them meanwhile.
    onVisibleChanged: if (visible) refresh()
    Component.onCompleted: refresh()

    Job {
        id: statusJob
        onFinished: code => {
            const s = code === 0 ? page.parse(output) : null
            page.hasRings = !!(s && s.available !== false)
            if (s && !writeJob.running && !page.queue.length) {
                page.leds = s
                page.loaded = true
            }
        }
    }
    Job {
        id: writeJob
        property var args: []
        onFinished: code => {
            const s = code === 0 ? page.parse(output) : null
            if (!s) {
                page.queue = []
                page.wanted = {}
                page.app.notice(qsTr("Stick LEDs not changed"), error)
                page.refresh()
                return
            }
            page.leds = s
            page.loaded = true
            // Picking a colour or brightness means wanting to see it, unless an on/off is queued.
            if ((args[0] === "colour" || args[0] === "brightness") && !s.enabled
                    && !page.queue.some(a => a[0] === "on" || a[0] === "off"))
                page.queue = page.queue.concat([["on"]])
            if (!page.queue.length)
                page.wanted = {}
            page.next()
        }
    }

    SwitchRow {
        title: qsTr("Stick LEDs")
        description: qsTr("The rings around both sticks")
        checked: page.ledsOn
        toggleEnabled: page.loaded
        onToggled: page.flip("enabled", on => [on ? "on" : "off"])
    }
    SwitchRow {
        title: qsTr("Same on both sticks")
        description: qsTr("Off: each stick has its own colour and brightness")
        checked: page.linked
        toggleEnabled: page.loaded
        onToggled: page.flip("linked", on => ["linked", on ? "on" : "off"])
    }
    SwitchRow {
        visible: !!page.leds.sidesAvailable
        title: qsTr("Side LEDs")
        description: qsTr("Light the side LEDs with their stick's colour")
        checked: page.shown("sides")
        toggleEnabled: page.loaded
        onToggled: page.flip("sides", on => ["sides", on ? "on" : "off"])
    }

    RowLayout {
        visible: !page.linked
        spacing: Theme.smallSpacing
        Repeater {
            model: [{ key: "left", label: qsTr("Left stick") }, { key: "right", label: qsTr("Right stick") }]
            delegate: Button {
                required property var modelData
                Layout.fillWidth: true
                text: modelData.label
                kind: page.side === modelData.key ? Button.Primary : Button.Secondary
                onClicked: page.side = modelData.key
            }
        }
    }

    QQC2.Label {
        text: qsTr("Colour")
        font.bold: true
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: swatches.implicitHeight + Theme.spacing * 2
        radius: Theme.radius
        color: Theme.surface
        enabled: page.loaded

        Flow {
            id: swatches
            anchors.fill: parent
            anchors.margins: Theme.spacing
            spacing: Theme.spacing

            Repeater {
                model: page.presets
                delegate: QQC2.AbstractButton {
                    id: swatch
                    required property string modelData
                    readonly property bool current: Qt.colorEqual(page.colour, modelData)
                    width: Theme.touchTarget
                    height: width
                    Accessible.name: modelData
                    onClicked: page.pick(Qt.color(modelData))
                    contentItem: Rectangle {
                        radius: width / 2
                        color: swatch.modelData
                        border.width: swatch.current ? 3 : 1
                        border.color: swatch.current ? Theme.accent : Theme.border
                    }
                    // Where a controller's focus is: a ring outside the swatch.
                    background: Rectangle {
                        anchors.centerIn: parent
                        width: parent.width + Theme.smallSpacing * 2
                        height: width
                        radius: width / 2
                        color: "transparent"
                        border.width: 2
                        border.color: Theme.accent
                        visible: swatch.visualFocus
                    }
                }
            }
            Button {
                height: Theme.touchTarget
                text: qsTr("Other colour…")
                onClicked: colourSheet.openWith(page.colour)
            }
        }
    }

    QQC2.Label {
        text: qsTr("Brightness")
        font.bold: true
    }
    ActionRow {
        title: qsTr("%1%").arg(slider.value)
        enabled: page.loaded

        QQC2.Slider {
            id: slider
            readonly property int saved: Math.round(page.edited.brightness * 100 / 255)
            Layout.preferredWidth: Theme.unit * 14
            from: 5
            to: 100
            stepSize: 5
            value: saved
            // Each change is a privileged write: applied once a drag ends or the arrow presses
            // pause; the saved value then takes the slider back over.
            onMoved: if (!pressed) apply.restart()
            onPressedChanged: if (!pressed) apply.restart()

            Timer {
                id: apply
                interval: 400
                onTriggered: page.set(["brightness", String(Math.round(slider.value * 255 / 100))]
                                      .concat(page.target()))
            }
            Connections {
                target: page
                function onEditedChanged() {
                    if (!slider.pressed && !apply.running)
                        slider.value = Qt.binding(() => slider.saved)
                }
            }
        }
    }

    // Hue across, saturation down, always at full intensity: brightness is the slider's job.
    // Qt's ColorDialog picks lightness instead, whose right half fades every hue to white.
    Sheet {
        id: colourSheet
        property real hue: 0
        property real sat: 1
        readonly property color picked: Qt.hsva(hue, sat, 1, 1)

        function openWith(c) {
            hue = c.hsvHue < 0 ? 0 : c.hsvHue
            sat = c.hsvSaturation
            open()
            field.forceActiveFocus()
        }

        contentItem: ColumnLayout {
            spacing: Theme.spacing

            QQC2.Label {
                text: page.linked ? qsTr("Colour") : page.side === "left"
                      ? qsTr("Left stick colour") : qsTr("Right stick colour")
                font.bold: true
                font.pointSize: Theme.titleFontSize
            }
            Item {
                id: field
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.unit * 9
                activeFocusOnTab: true

                function take(x, y) {
                    colourSheet.hue = Math.max(0, Math.min(1, x / width))
                    colourSheet.sat = 1 - Math.max(0, Math.min(1, y / height))
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radius
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0 / 6; color: "#ff0000" }
                        GradientStop { position: 1 / 6; color: "#ffff00" }
                        GradientStop { position: 2 / 6; color: "#00ff00" }
                        GradientStop { position: 3 / 6; color: "#00ffff" }
                        GradientStop { position: 4 / 6; color: "#0000ff" }
                        GradientStop { position: 5 / 6; color: "#ff00ff" }
                        GradientStop { position: 6 / 6; color: "#ff0000" }
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radius
                    border.width: field.activeFocus ? 2 : 1
                    border.color: field.activeFocus ? Theme.accent : Theme.border
                    gradient: Gradient {
                        GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 1; color: "#ffffff" }
                    }
                }
                Rectangle {
                    x: colourSheet.hue * field.width - width / 2
                    y: (1 - colourSheet.sat) * field.height - height / 2
                    width: Theme.touchTarget / 2
                    height: width
                    radius: width / 2
                    color: colourSheet.picked
                    border.width: 3
                    border.color: "#ffffff"
                }
                MouseArea {
                    anchors.fill: parent
                    preventStealing: true
                    onPressed: mouse => field.take(mouse.x, mouse.y)
                    onPositionChanged: mouse => field.take(mouse.x, mouse.y)
                }
                // The d-pad moves the mark; A takes it, B (Escape) cancels.
                Keys.onLeftPressed: colourSheet.hue = (colourSheet.hue + 0.98) % 1
                Keys.onRightPressed: colourSheet.hue = (colourSheet.hue + 0.02) % 1
                Keys.onUpPressed: colourSheet.sat = Math.min(1, colourSheet.sat + 0.1)
                Keys.onDownPressed: colourSheet.sat = Math.max(0, colourSheet.sat - 0.1)
                Keys.onSpacePressed: useButton.clicked()
                Keys.onReturnPressed: useButton.clicked()
            }
            RowLayout {
                spacing: Theme.spacing
                Rectangle {
                    implicitWidth: Theme.touchTarget
                    implicitHeight: Theme.touchTarget
                    radius: width / 2
                    color: colourSheet.picked
                    border.color: Theme.border
                }
                Item { Layout.fillWidth: true }
                Button {
                    text: qsTr("Cancel")
                    onClicked: colourSheet.close()
                }
                Button {
                    id: useButton
                    text: qsTr("Use colour")
                    kind: Button.Primary
                    onClicked: {
                        colourSheet.close()
                        page.pick(colourSheet.picked)
                    }
                }
            }
        }
    }
}
