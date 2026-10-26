// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

// A confirmation (okText set) or a plain message (okText empty).
Kirigami.PromptDialog {
    id: dialog

    property string okText

    standardButtons: okText ? Kirigami.Dialog.Cancel : Kirigami.Dialog.Ok
    customFooterActions: okText ? [okAction] : []
    onClosed: destroy()
    // Focus starts on Cancel (OK for a message), so a controller's A never confirms by accident.
    onOpened: {
        const button = standardButton(okText ? Kirigami.Dialog.Cancel : Kirigami.Dialog.Ok);
        if (button) {
            button.forceActiveFocus(Qt.TabFocusReason);
        }
    }

    Kirigami.Action {
        id: okAction
        text: dialog.okText
        icon.name: "dialog-ok"
        onTriggered: dialog.accept()
    }
}
