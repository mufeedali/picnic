// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick

import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.private.mobileshell.quicksettingsplugin as QS
import org.kde.plasma.private.mobileshell.state as MobileShellState

QS.QuickSetting {
    id: root

    text: i18n("Stick LEDs")
    icon: "input-gamepad-symbolic"
    status: enabled ? i18n("On") : i18n("Off")
    settingsCommand: "picnic-tools --leds"
    enabled: false

    // Shown until picnic-leds reports no rings: a lost status call must not hide it.
    available: true
    property bool statusKnown: false
    property int serial: 0

    // Sources are shared by command string: give each run its own.
    function run(command) {
        serial += 1;
        runner.connectSource(command + " # " + serial);
    }

    // The state shown is the state asked for: a stale tile must not flip the rings the other way.
    function toggle() {
        enabled = !enabled;
        run("pkexec /usr/bin/picnic-leds " + (enabled ? "on" : "off"));
    }

    Component.onCompleted: run("picnic-leds status")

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

    // Changes made elsewhere (Picnic Tools, Pocknix Control) show the next time the drawer opens.
    Connections {
        target: MobileShellState.ShellDBusClient

        function onIsActionDrawerOpenChanged() {
            if (MobileShellState.ShellDBusClient.isActionDrawerOpen) {
                root.run(root.statusKnown ? "cat /etc/pocknix/led.json" : "picnic-leds status");
            }
        }
    }
}
