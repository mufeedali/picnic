// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick

import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.private.mobileshell.quicksettingsplugin as QS

QS.QuickSetting {
    id: root

    text: i18n("Stick LEDs")
    icon: "input-gamepad-symbolic"
    status: enabled ? i18n("On") : i18n("Off")
    settingsCommand: "pocknix-tools --leds"
    enabled: false

    // Shown until pocknix-leds reports no rings: a lost status call must not hide it.
    available: true
    property bool statusKnown: false
    property int serial: 0

    // Sources are shared by command string: give each run its own.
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
            if (state.available !== undefined) {
                root.available = state.available;
                root.statusKnown = true;
            }
            root.enabled = !!state.enabled;
        }
    }

    // Picks up changes made elsewhere; cat is cheaper than pocknix-leds once availability is known.
    Timer {
        interval: 15000
        repeat: true
        running: root.available
        onTriggered: root.run(root.statusKnown ? "cat /etc/pocknix/led.json" : "pocknix-leds status")
    }
}
