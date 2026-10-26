// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick

import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.private.mobileshell.quicksettingsplugin as QS

QS.QuickSetting {
    id: root

    text: i18n("Pad keys")
    icon: "input-gamepad"
    status: enabled ? i18n("On in apps") : i18n("Off")
    enabled: false
    property int serial: 0

    // Sources are shared by command string: give each run its own.
    function run(command) {
        serial += 1;
        runner.connectSource(command + " # " + serial);
    }

    function toggle() {
        enabled = !enabled;
        run("picnic-padkeys " + (enabled ? "on" : "off"));
    }

    Component.onCompleted: run("picnic-padkeys status")

    P5Support.DataSource {
        id: runner
        engine: "executable"

        onNewData: (source, data) => {
            disconnectSource(source);
            try {
                root.enabled = !!JSON.parse(data["stdout"]).enabled;
            } catch (e) {
            }
        }
    }
}
