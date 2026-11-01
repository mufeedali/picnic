// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard
import org.picnic.tools

FormCard.FormCardPage {
    id: page

    objectName: "stickLeds"
    title: i18n("Stick LEDs")

    readonly property var leds: Leds.state
    readonly property color colour: Qt.rgba(leds.left.r / 255, leds.left.g / 255, leds.left.b / 255, 1)
    readonly property var presets: ["#ffffff", "#ff2020", "#ff8000", "#ffd000", "#20ff40", "#00c0ff",
                                    "#2040ff", "#a020ff", "#ff40c0"]

    function pick(c) {
        Leds.set(["colour", c.toString().slice(1, 7)]);
    }

    Component.onCompleted: Leds.refresh()

    FormCard.FormCard {
        Layout.topMargin: Kirigami.Units.largeSpacing

        FormCard.FormSwitchDelegate {
            text: i18n("On")
            enabled: Leds.loaded
            checked: Leds.enabled
            onToggled: {
                checked = Qt.binding(() => Leds.enabled);
                Leds.toggle();
            }
        }
    }

    FormCard.FormHeader {
        title: i18n("Colour")
    }

    FormCard.FormCard {
        enabled: Leds.loaded

        FormCard.AbstractFormDelegate {
            background: null
            contentItem: Flow {
                spacing: Kirigami.Units.largeSpacing

                Repeater {
                    model: page.presets
                    delegate: QQC2.AbstractButton {
                        id: swatch
                        required property string modelData
                        width: Kirigami.Units.gridUnit * 2.5
                        height: width
                        Accessible.name: modelData
                        onClicked: page.pick(Qt.color(modelData))
                        contentItem: Rectangle {
                            radius: width / 2
                            color: swatch.modelData
                            border.width: Qt.colorEqual(page.colour, swatch.modelData) ? 3 : 1
                            border.color: Qt.colorEqual(page.colour, swatch.modelData)
                                ? Kirigami.Theme.highlightColor : Kirigami.Theme.disabledTextColor
                        }
                        // Where a controller or keyboard is: a ring outside the swatch.
                        background: Rectangle {
                            anchors.centerIn: parent
                            width: parent.width + Kirigami.Units.smallSpacing * 2
                            height: width
                            radius: width / 2
                            color: "transparent"
                            border.width: 2
                            border.color: Kirigami.Theme.focusColor
                            visible: swatch.visualFocus
                        }
                    }
                }
            }
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormButtonDelegate {
            text: i18n("Other colour…")
            icon.name: "color-picker"
            onClicked: colourDialog.open()
        }
    }

    FormCard.FormHeader {
        title: i18n("Brightness")
    }

    FormCard.FormCard {
        enabled: Leds.loaded

        FormCard.AbstractFormDelegate {
            background: null
            contentItem: RowLayout {
                QQC2.Slider {
                    id: slider
                    Layout.fillWidth: true
                    from: 5
                    to: 100
                    stepSize: 5
                    value: Math.round(page.leds.left.brightness * 100 / 255)
                    // Each change is a privileged write: applied once a drag ends or the arrow
                    // presses pause; the saved value then takes the slider back over.
                    onMoved: if (!pressed) {
                        apply.restart();
                    }
                    onPressedChanged: if (!pressed) {
                        apply.restart();
                    }

                    Timer {
                        id: apply
                        interval: 400
                        onTriggered: Leds.set(["brightness", String(Math.round(slider.value * 255 / 100))])
                    }

                    Connections {
                        target: Leds
                        function onStateChanged() {
                            if (!slider.pressed && !apply.running) {
                                slider.value = Qt.binding(() => Math.round(page.leds.left.brightness * 100 / 255));
                            }
                        }
                    }
                }
                QQC2.Label {
                    text: i18n("%1%", slider.value)
                    Layout.minimumWidth: Kirigami.Units.gridUnit * 2.5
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
