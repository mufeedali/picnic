// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard
import org.picnic.tools

// Picnic's own device settings; none of this exists in Pocknix.
ColumnLayout {
    id: section

    property var leds: ({available: false})
    property bool hasPadKeys: Shell.have("picnic-padkeys")
    property bool padKeys: false

    spacing: 0
    visible: leds.available || hasPadKeys

    function refresh() {
        if (Shell.have("picnic-leds")) {
            Shell.run(["picnic-leds", "status"], (code, out) => {
                try {
                    leds = JSON.parse(out);
                } catch (e) {
                }
            });
        }
        if (hasPadKeys) {
            Shell.run(["picnic-padkeys", "status"], (code, out) => {
                try {
                    padKeys = JSON.parse(out).enabled;
                } catch (e) {
                }
            });
        }
    }

    Component.onCompleted: refresh()

    FormCard.FormHeader {
        title: i18n("This device")
    }

    FormCard.FormCard {
        FormCard.FormSwitchDelegate {
            visible: section.leds.available
            text: i18n("Stick LEDs")
            checked: !!section.leds.enabled
            onToggled: {
                checked = Qt.binding(() => !!section.leds.enabled);
                Shell.run(["pkexec", "/usr/bin/picnic-leds", section.leds.enabled ? "off" : "on"], (code, out) => {
                    if (code === 0) {
                        section.leds = JSON.parse(out);
                    } else {
                        applicationWindow().showPassiveNotification(i18n("Could not change the stick LEDs."));
                    }
                });
            }
        }
        FormCard.FormButtonDelegate {
            visible: section.leds.available
            text: i18n("Stick LED colour and brightness")
            icon.name: "color-management"
            onClicked: applicationWindow().pageStack.push(Qt.resolvedUrl("StickLedsPage.qml"))
        }
        FormCard.FormDelegateSeparator {
            visible: section.leds.available && section.hasPadKeys
        }
        FormCard.FormSwitchDelegate {
            visible: section.hasPadKeys
            text: i18n("Controller as keyboard in apps")
            description: i18n("The d-pad and buttons move around apps and the home screen. Games, emulators, ES-DE and anything fullscreen keep the controller.")
            checked: section.padKeys
            onToggled: {
                checked = Qt.binding(() => section.padKeys);
                Shell.run(["picnic-padkeys", section.padKeys ? "off" : "on"], () => section.refresh());
            }
        }
    }
}
