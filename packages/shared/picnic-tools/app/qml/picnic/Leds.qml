// SPDX-License-Identifier: GPL-2.0-or-later
pragma Singleton

import QtQuick
import org.picnic.tools

// The stick LED settings, shared by every view of them. Re-read whenever led.json changes,
// whoever changed it (this app, the quick setting, Pocknix Control).
QtObject {
    id: leds

    readonly property bool installed: Shell.have("picnic-leds")
    property var state: ({available: false, enabled: false, left: {r: 0, g: 0, b: 0, brightness: 0}})

    signal failed()

    function refresh() {
        if (!installed) {
            return;
        }
        Shell.run(["picnic-leds", "status"], (code, out) => {
            try {
                state = JSON.parse(out);
            } catch (e) {
            }
        });
    }

    // Every change goes through picnic-leds, which prints the settings it leaves.
    function set(args) {
        Shell.run(["pkexec", "/usr/bin/picnic-leds"].concat(args), (code, out) => {
            if (code !== 0) {
                failed();
                refresh();
                return;
            }
            state = JSON.parse(out);
            // Picking a colour or brightness means wanting to see it.
            if (!state.enabled && args[0] !== "off") {
                set(["on"]);
            }
        });
    }

    property FileWatcher watcher: FileWatcher {
        path: "/etc/pocknix/led.json"
        onChanged: leds.refresh()
    }

    Component.onCompleted: refresh()
}
