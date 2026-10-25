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

    // Shown until pocknix-leds says there are no rings: a status that never answers (the shell
    // rebuilds the quick settings, destroying a tile mid-call) must not hide it for the session.
    available: true
    property bool statusKnown: false
    property int serial: 0

    // Sources are shared by command string, so each run gets its own: a rebuilt tile must not
    // wait on a run its destroyed predecessor started.
    function run(command) {
        serial += 1;
        runner.connectSource(command + " # " + serial);
    }

    function toggle() {
        enabled = !enabled;
        run("pkexec /usr/bin/pocknix-leds toggle");
    }

    Component.onCompleted: run("pocknix-leds status")

    P5Support.DataSource {
        id: runner
        engine: "executable"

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
                root.statusKnown = true;
            }
            root.enabled = !!state.enabled;
        }
    }

    // Changes made in Pocknix Tools or game mode: reading the file needs neither python nor root.
    // Until a status has answered, ask pocknix-leds instead.
    Timer {
        interval: 15000
        repeat: true
        running: root.available
        onTriggered: root.run(root.statusKnown ? "cat /etc/pocknix/led.json" : "pocknix-leds status")
    }
}
