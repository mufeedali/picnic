// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.kirigamiaddons.formcard as FormCard
import org.picnic.tools

FormCard.FormCardPage {
    id: page

    property var desktops: []
    readonly property var window: applicationWindow()

    title: i18n("Desktop")

    // The list as the CLI has it now, not as it was when the page opened.
    function load() {
        Shell.run(["pocknix-desktop-select", "list"], (code, out) => {
            if (code === 0) {
                desktops = window.desktopRows(out);
            }
        });
    }

    Component.onCompleted: load()

    FormCard.FormHeader {
        title: i18n("Desktop to use in desktop mode")
    }

    FormCard.FormCard {
        Repeater {
            model: page.desktops
            delegate: FormCard.FormRadioDelegate {
                required property var modelData
                text: modelData.label
                // The mark follows the active desktop, not the last tap: a cancelled switch keeps it.
                autoExclusive: false
                checked: modelData.active
                onToggled: {
                    checked = Qt.binding(() => modelData.active);
                    if (modelData.active) {
                        return;
                    }
                    page.window.confirm(i18n("Switch to %1 now?", modelData.label),
                        i18n("This logs out of the current desktop, so open apps close: save your work first. Desktop mode then always starts %1.", modelData.label),
                        i18n("Switch"), () => Shell.run(["pocknix-desktop-select", modelData.name, "--now"], (code, out, err) => {
                            page.load();
                            if (code !== 0) {
                                page.window.message(i18n("Could not switch to %1", modelData.label), page.window.tail(out + err, 3));
                            }
                        }));
                }
            }
        }
    }
}
