// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard
import org.picnic.tools

FormCard.FormCardPage {
    id: page

    // The internal install, from an SD card boot.
    property bool internal: false
    property var snapshots: []
    property bool loaded: false
    property string error

    title: internal ? i18n("Roll back the internal install") : i18n("Roll back")

    readonly property var flag: internal ? ["--internal"] : []
    readonly property var window: applicationWindow()

    Component.onCompleted: load()

    // pocknix-rollback --list: a header, then id, date, time, ok, kernel, targets...
    function load() {
        Shell.run(["pkexec", "/usr/bin/pocknix-rollback"].concat(flag, ["--list"]), (c, out, err) => {
            error = c === 0 ? "" : window.tail(out + err, 3);
            snapshots = c !== 0 ? [] : out.trim().split("\n").slice(1).filter(l => l.trim()).map(l => {
                const f = l.trim().split(/\s+/);
                return {id: f[0], when: f[1] + " " + f[2], kernel: f[4] === "yes", what: f.slice(5).join(" ")};
            }).sort((a, b) => b.id.localeCompare(a.id));
            loaded = true;
        });
    }

    function rollBack(s) {
        window.confirm(i18n("Roll back to snapshot %1?", s.id),
            i18n("Everything that update changed is undone, including the kernel if it was part of it. /home (games, saves) and logs are kept.\n\n%1",
                 internal ? i18n("Takes effect the next time the device boots from internal storage.")
                          : i18n("The device should reboot right after.")),
            i18n("Roll back"), () => window.runTask(i18n("Rolling back"),
                ["pkexec", "/usr/bin/pocknix-rollback"].concat(flag, ["--to", s.id, "--yes"]), false, (code) => {
                    load();
                    if (code !== 0) {
                        window.message(i18n("Rollback failed"), i18n("Nothing was changed. The output says why."));
                    } else if (internal) {
                        window.message(i18n("Internal install rolled back"),
                            i18n("It boots into snapshot %1 next time you start from internal storage.", s.id));
                    } else {
                        window.confirm(i18n("Rolled back to snapshot %1", s.id), i18n("A reboot completes it."),
                                       i18n("Reboot now"), () => Shell.run(["systemctl", "reboot"]));
                    }
                }));
    }

    FormCard.FormHeader {
        title: i18n("Newest first. /home (games, saves) is never touched.")
    }

    FormCard.FormCard {
        FormCard.FormTextDelegate {
            visible: !page.loaded
            text: i18n("Loading…")
        }
        FormCard.FormTextDelegate {
            visible: page.loaded && page.snapshots.length === 0
            text: page.error ? i18n("Could not list the snapshots.") : i18n("No snapshots found. Snapshots are taken automatically before every update.")
            description: page.error
        }
        Repeater {
            model: page.snapshots
            delegate: FormCard.FormButtonDelegate {
                required property var modelData
                text: i18n("Snapshot %1 · %2", modelData.id, modelData.when)
                description: modelData.what + (modelData.kernel ? i18n(" · incl. kernel") : "")
                onClicked: page.rollBack(modelData)
            }
        }
    }
}
