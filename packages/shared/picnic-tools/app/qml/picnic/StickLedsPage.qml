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

    title: i18n("Stick LEDs")

    property var leds: ({available: false, enabled: false, left: {r: 0, g: 0, b: 0, brightness: 0}})
    readonly property color colour: Qt.rgba(leds.left.r / 255, leds.left.g / 255, leds.left.b / 255, 1)
    readonly property var presets: ["#ffffff", "#ff2020", "#ff8000", "#ffd000", "#20ff40", "#00c0ff",
                                    "#2040ff", "#a020ff", "#ff40c0"]

    // Every change goes through picnic-leds, which prints the settings it leaves.
    function set(args) {
        Shell.run(["pkexec", "/usr/bin/picnic-leds"].concat(args), (code, out) => {
            if (code !== 0) {
                applicationWindow().showPassiveNotification(i18n("Could not change the stick LEDs."));
                return;
            }
            leds = JSON.parse(out);
            // Picking a colour or brightness means wanting to see it.
            if (!leds.enabled && args[0] !== "off") {
                set(["on"]);
            }
        });
    }

    function pick(c) {
        set(["colour", c.toString().slice(1, 7)]);
    }

    Component.onCompleted: Shell.run(["picnic-leds", "status"], (code, out) => {
        try {
            leds = JSON.parse(out);
        } catch (e) {
        }
    })

    FormCard.FormCard {
        Layout.topMargin: Kirigami.Units.largeSpacing

        FormCard.FormSwitchDelegate {
            text: i18n("On")
            checked: page.leds.enabled
            onToggled: {
                checked = Qt.binding(() => page.leds.enabled);
                page.set([page.leds.enabled ? "off" : "on"]);
            }
        }
    }

    FormCard.FormHeader {
        title: i18n("Colour")
    }

    FormCard.FormCard {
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
                    // Applied when let go: each change is a privileged write.
                    onPressedChanged: if (!pressed) {
                        page.set(["brightness", String(Math.round(value * 255 / 100))]);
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
