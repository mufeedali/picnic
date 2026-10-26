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
        Shell.run(["pkexec", "/usr/bin/pocknix-rollback", "--list"], (c, out) => {
            const lines = out.trim().split("\n");
            // Header first, then newest first.
            snapshots = c === 0 && lines.length > 1 ? [lines[0]].concat(lines.slice(1).sort().reverse()).join("\n") : "";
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
        QQC2.Label {
            Layout.fillWidth: true
            text: page.snapshots
            visible: page.snapshots
            font.family: "monospace"
            textFormat: Text.PlainText
            wrapMode: Text.NoWrap
            elide: Text.ElideRight
        }
    }
}
