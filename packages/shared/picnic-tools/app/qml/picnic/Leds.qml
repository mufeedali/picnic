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
    // Until the first status arrives the state above is a placeholder, not the device's.
    property bool loaded: false
    // What the switches show: the last on/off asked for while it is still being written.
    readonly property bool enabled: wanted === null ? !!state.enabled : wanted
    property var wanted: null

    // picnic-leds read-modify-writes led.json, so two at once can lose a change: one at a time.
    property var queue: []
    property bool busy: false
    property int reads: 0

    signal failed()

    // The settings picnic-leds printed, or null when it printed something else.
    function parse(out) {
        try {
            const s = JSON.parse(out);
            return s && s.left ? s : null;
        } catch (e) {
            return null;
        }
    }

    function refresh() {
        if (!installed) {
            return;
        }
        const read = ++reads;
        Shell.run(["picnic-leds", "status"], (code, out) => {
            const s = parse(out);
            // A newer read, or a write since, knows better.
            if (s && read === reads && !busy && !queue.length) {
                state = s;
                loaded = true;
            }
        });
    }

    function toggle() {
        wanted = !enabled;
        set([wanted ? "on" : "off"]);
    }

    function set(args) {
        queue = queue.concat([args]);
        next();
    }

    // Every change goes through picnic-leds, which prints the settings it leaves.
    function next() {
        if (busy || !queue.length) {
            return;
        }
        const args = queue[0];
        queue = queue.slice(1);
        busy = true;
        Shell.run(["pkexec", "/usr/bin/picnic-leds"].concat(args), (code, out) => {
            busy = false;
            const s = code === 0 ? parse(out) : null;
            if (!s) {
                queue = [];
                wanted = null;
                failed();
                refresh();
                return;
            }
            state = s;
            loaded = true;
            // Picking a colour or brightness means wanting to see it, unless an on/off is queued.
            if (!s.enabled && args[0] !== "off" && !queue.some(a => a[0] === "on" || a[0] === "off")) {
                queue = queue.concat([["on"]]);
            }
            if (!queue.length) {
                wanted = null;
            }
            next();
        });
    }

    property FileWatcher watcher: FileWatcher {
        path: "/etc/pocknix/led.json"
        onChanged: leds.refresh()
    }

    Component.onCompleted: refresh()
}
