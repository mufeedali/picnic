// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import org.kde.kirigamiaddons.formcard as FormCard
import org.picnic.tools

FormCard.FormCardPage {
    id: page

    property var emulators: []
    readonly property var window: applicationWindow()

    title: i18n("Emulator defaults")

    function reset(name, label) {
        window.confirm(i18n("Restore the defaults for %1?", label),
            i18n("The current settings file is kept next to the new one as a .bak-<date> copy. Games, saves and controller profiles are not touched."),
            i18n("Restore"), () => Shell.run(["pocknix-roms-init", "--reset", name], (code, out, err) => {
                if (code === 0) {
                    window.showPassiveNotification(i18n("Default settings restored for %1.", label));
                } else {
                    window.message(i18n("Restoring defaults failed"), window.tail(out + err, 3));
                }
            }));
    }

    FormCard.FormHeader {
        title: i18n("Restore the Pocknix default settings for:")
    }

    FormCard.FormCard {
        Repeater {
            model: page.emulators
            delegate: FormCard.FormButtonDelegate {
                required property var modelData
                text: modelData.label
                onClicked: page.reset(modelData.name, modelData.label)
            }
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormButtonDelegate {
            text: i18n("All of them")
            onClicked: page.reset("all", i18n("every emulator"))
        }
    }
}
