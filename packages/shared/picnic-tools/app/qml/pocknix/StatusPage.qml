// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.picnic.tools

// pocknix-base status and the snapshot list, as the tools print them.
Kirigami.ScrollablePage {
    id: page

    title: i18n("System status")

    property string status: i18n("Loading…")
    property string snapshots

    Component.onCompleted: {
        Shell.run(["pocknix-base", "status"], (c, out, err) => {
            status = (out + err).trim() || i18n("pocknix-base status printed nothing (exit code %1).", c);
        });
        Shell.run(["pkexec", "/usr/bin/pocknix-rollback", "--list"], (c, out, err) => {
            const lines = out.trim().split("\n");
            if (c !== 0) {
                snapshots = i18n("Could not list snapshots: %1", applicationWindow().tail(out + err, 2));
            } else {
                // Header first, then newest first.
                snapshots = lines.length > 1 ? [lines[0]].concat(lines.slice(1).sort().reverse()).join("\n")
                                             : i18n("None yet. One is taken before every update.");
            }
        });
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        QQC2.Label {
            Layout.fillWidth: true
            text: page.status
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
        Kirigami.Heading {
            level: 3
            text: i18n("Snapshots")
            visible: page.snapshots
        }
        Flickable {
            Layout.fillWidth: true
            implicitHeight: snapshotList.implicitHeight
            visible: page.snapshots
            contentWidth: snapshotList.implicitWidth
            flickableDirection: Flickable.HorizontalFlick
            clip: true

            QQC2.Label {
                id: snapshotList
                text: page.snapshots
                font.family: "monospace"
                textFormat: Text.PlainText
                wrapMode: Text.NoWrap
            }
        }
    }
}
