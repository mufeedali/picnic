// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick

import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.private.mobileshell.quicksettingsplugin as QS

// The stick LED rings through pocknix-leds (pocknix-decky), the settings Pocknix Control keeps.
QS.QuickSetting {
    id: root

    text: i18n("Stick LEDs")
    icon: "input-gamepad-symbolic"
    status: enabled ? i18n("On") : i18n("Off")
    settingsCommand: "pocknix-tools --leds"
    enabled: false
    available: false

    function toggle() {
        enabled = !enabled;
        runner.connectSource("pkexec /usr/bin/pocknix-leds toggle");
    }

    P5Support.DataSource {
        id: runner
        engine: "executable"
        connectedSources: ["pocknix-leds status"]

        onNewData: (source, data) => {
            disconnectSource(source);
            let state;
            try {
                state = JSON.parse(data["stdout"]);
            } catch (e) {
                return;
            }
            // pocknix-leds prints availability; the settings file alone does not have it
            if (state.available !== undefined) {
                root.available = state.available;
            }
            root.enabled = !!state.enabled;
        }
    }

    // Changes made in Pocknix Tools or game mode; reading the file needs neither python nor root.
    Timer {
        interval: 15000
        repeat: true
        running: root.available
        onTriggered: runner.connectSource("cat /etc/pocknix/led.json")
    }
}
