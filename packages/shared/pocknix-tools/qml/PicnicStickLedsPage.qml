// SPDX-License-Identifier: GPL-2.0-or-later
// Picnic: the stick LED rings, through picnic-leds (pocknix-decky). Off the rail without it.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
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
    property var leds: ({ enabled: false, left: { r: 0, g: 0, b: 0, brightness: 0 } })
    // What the switch shows: the last on/off asked for while it is still being written.
    property var wanted: null
    readonly property bool ledsOn: wanted === null ? !!leds.enabled : wanted
    readonly property color colour: Qt.rgba(leds.left.r / 255, leds.left.g / 255, leds.left.b / 255, 1)
    readonly property var presets: ["#ffffff", "#ff2020", "#ff8000", "#ffd000", "#20ff40", "#00c0ff",
                                    "#2040ff", "#a020ff", "#ff40c0"]
    // picnic-leds read-modify-writes led.json, so two writes at once can lose one.
    property var queue: []
    property bool jumped: false

    function parse(out) {
        try {
            const s = JSON.parse(out)
            return s && s.left ? s : null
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
    function toggle() {
        wanted = !ledsOn
        set([wanted ? "on" : "off"])
    }
    function pick(c) {
        set(["colour", c.toString().slice(1, 7)])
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
                page.wanted = null
                page.app.notice(qsTr("Stick LEDs not changed"), error)
                page.refresh()
                return
            }
            page.leds = s
            page.loaded = true
            // Picking a colour or brightness means wanting to see it, unless an on/off is queued.
            if (!s.enabled && args[0] !== "off" && !page.queue.some(a => a[0] === "on" || a[0] === "off"))
                page.queue = page.queue.concat([["on"]])
            if (!page.queue.length)
                page.wanted = null
            page.next()
        }
    }

    SwitchRow {
        title: qsTr("Stick LEDs")
        description: qsTr("The rings around both sticks")
        checked: page.ledsOn
        toggleEnabled: page.loaded
        onToggled: page.toggle()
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
                onClicked: colourDialog.open()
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
            Layout.preferredWidth: Theme.unit * 14
            from: 5
            to: 100
            stepSize: 5
            value: Math.round(page.leds.left.brightness * 100 / 255)
            // Each change is a privileged write: applied once a drag ends or the arrow presses
            // pause; the saved value then takes the slider back over.
            onMoved: if (!pressed) apply.restart()
            onPressedChanged: if (!pressed) apply.restart()

            Timer {
                id: apply
                interval: 400
                onTriggered: page.set(["brightness", String(Math.round(slider.value * 255 / 100))])
            }
            Connections {
                target: page
                function onLedsChanged() {
                    if (!slider.pressed && !apply.running)
                        slider.value = Qt.binding(() => Math.round(page.leds.left.brightness * 100 / 255))
                }
            }
        }
    }

    ColorDialog {
        id: colourDialog
        selectedColor: page.colour
        onAccepted: page.pick(selectedColor)
    }
}
