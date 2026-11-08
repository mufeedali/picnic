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
    settingsCommand: "pocknix-tools --leds"
    enabled: false

    // Shown until picnic-leds reports no rings: a lost status call must not hide it.
    available: true
    property bool statusKnown: false
    property int serial: 0
    // Answers can arrive out of order: the newest applied one.
    property int newest: 0
    // One write at a time (two in flight land in either order); taps meanwhile set the wanted state.
    property bool writing: false
    property var wanted: null

    // Sources are shared by command string: give each run its own, tagged read or write.
    function run(command, write) {
        serial += 1;
        runner.connectSource(command + " # " + serial + (write ? " w" : " r"));
    }

    function write(on) {
        writing = true;
        run("pkexec /usr/bin/picnic-leds " + (on ? "on" : "off"), true);
    }

    // The state shown is the state asked for: a stale tile must not flip the rings the other way.
    function toggle() {
        wanted = !enabled;
        enabled = wanted;
        if (!writing) {
            write(wanted);
        }
    }

    function status() {
        run(statusKnown ? "cat /etc/pocknix/led.json" : "picnic-leds status", false);
    }

    Component.onCompleted: status()

    P5Support.DataSource {
        id: runner
        engine: "executable"

        onNewData: (source, data) => {
            disconnectSource(source);
            const tag = source.slice(source.lastIndexOf(" # ") + 3).split(" ");
            const n = parseInt(tag[0]);
            const write = tag[1] === "w";
            if (write) {
                root.writing = false;
            }
            let state;
            try {
                state = JSON.parse(data["stdout"]);
            } catch (e) {
                // A failed write leaves the tile showing what was asked for: read what is.
                if (write) {
                    root.wanted = null;
                    root.status();
                }
                return;
            }
            // Tapped again while this was written: write the newest wish.
            if (write && root.wanted !== null && root.wanted !== !!state.enabled) {
                root.write(root.wanted);
                return;
            }
            if (write) {
                root.wanted = null;
            }
            // A read from before a write, or answered while one is in flight, is stale.
            if (n < root.newest || (!write && root.writing)) {
                return;
            }
            root.newest = n;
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
                root.status();
            }
        }
    }
}
