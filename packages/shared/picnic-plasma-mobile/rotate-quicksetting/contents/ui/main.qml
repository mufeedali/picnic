// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick

import org.kde.plasma.private.mobileshell.quicksettingsplugin as QS
import org.kde.plasma.private.mobileshell.rotationplugin as RotationPlugin
import org.kde.plasma.private.mobileshell.state as MobileShellState
import org.kde.plasma.quicksetting.screenrotation

// The floating rotate button's job (plasma-mobile 0004 drops the button), on demand.
QS.QuickSetting {
    id: root

    readonly property bool suggested: RotationPlugin.RotationUtil.showRotationButton

    text: i18n("Rotate")
    icon: "object-rotate-right"
    status: ScreenRotationUtil.autoScreenRotationEnabled ? i18n("Auto-rotate is on")
          : suggested ? i18n("Tap to match the device") : i18n("Matches the device")
    settingsCommand: "plasma-open-settings kcm_kscreen"
    enabled: false
    available: ScreenRotationUtil.available

    property bool rotateRequested: false

    function toggle() {
        if (!suggested) {
            return;
        }
        rotateRequested = true;
        MobileShellState.ShellDBusClient.closeActionDrawer();
    }

    // Rotate once the drawer is gone, so it is not caught mid-close by the new layout.
    Connections {
        target: MobileShellState.ShellDBusClient

        function onIsActionDrawerOpenChanged() {
            // Opening again cancels a request whose close never came.
            if (MobileShellState.ShellDBusClient.isActionDrawerOpen) {
                root.rotateRequested = false;
            } else if (root.rotateRequested) {
                root.rotateRequested = false;
                RotationPlugin.RotationUtil.rotateToSuggestedRotation();
            }
        }
    }
}
