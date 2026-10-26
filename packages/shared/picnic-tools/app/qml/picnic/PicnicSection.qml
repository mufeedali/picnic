// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard
import org.picnic.tools

// Picnic's own device settings; none of this exists in Pocknix.
ColumnLayout {
    id: section

    spacing: 0
    visible: Leds.state.available

    function refresh() {
        Leds.refresh();
    }

    Connections {
        target: Leds
        function onFailed() {
            applicationWindow().showPassiveNotification(i18n("Could not change the stick LEDs."));
        }
    }

    FormCard.FormHeader {
        title: i18n("This device")
    }

    FormCard.FormCard {
        FormCard.FormSwitchDelegate {
            text: i18n("Stick LEDs")
            checked: Leds.state.enabled
            onToggled: {
                checked = Qt.binding(() => Leds.state.enabled);
                Leds.set([Leds.state.enabled ? "off" : "on"]);
            }
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormButtonDelegate {
            text: i18n("Stick LED colour and brightness")
            icon.name: "color-management"
            onClicked: applicationWindow().pageStack.push(Qt.resolvedUrl("StickLedsPage.qml"))
        }
    }
}
