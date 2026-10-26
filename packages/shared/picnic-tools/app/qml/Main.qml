// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard

Kirigami.ApplicationWindow {
    id: root

    // "leds" opens on the stick LEDs (picnic-tools --leds).
    property string startPage

    title: i18n("Picnic Tools")
    minimumWidth: Kirigami.Units.gridUnit * 18
    width: Kirigami.Units.gridUnit * 26
    height: Kirigami.Units.gridUnit * 40

    // Pages and sections act through these, so every confirmation and log looks the same.

    function confirm(title, text, okText, accepted) {
        const dialog = promptComponent.createObject(root, {title: title, subtitle: text, okText: okText});
        dialog.accepted.connect(accepted);
        dialog.open();
    }

    function message(title, text) {
        promptComponent.createObject(root, {title: title, subtitle: text, okText: "", }).open();
    }

    // A long command in its own page; done(exitCode, output) once it ends.
    function runTask(title, command, terminal, done) {
        pageStack.layers.push(Qt.resolvedUrl("common/LogPage.qml"),
                              {title: title, command: command, terminal: terminal, done: done});
    }

    // key=value lines, as the Pocknix tools print their status.
    function keyValues(text) {
        const out = {};
        for (const line of text.split("\n")) {
            const i = line.indexOf("=");
            if (i > 0) {
                out[line.slice(0, i)] = line.slice(i + 1);
            }
        }
        return out;
    }

    // The last few lines of a failed command, for its error message.
    function tail(text, lines) {
        return text.trim().split("\n").slice(-(lines || 4)).join("\n");
    }

    Component {
        id: promptComponent
        Prompt {}
    }

    pageStack.initialPage: FormCard.FormCardPage {
        id: home
        title: i18n("Picnic Tools")

        PicnicSection {
            id: picnic
            Layout.fillWidth: true
        }
        PocknixSection {
            id: pocknix
            Layout.fillWidth: true
        }
    }

    // Back from another app or a log page: what it did may have changed any of this.
    onActiveChanged: if (active) {
        picnic.refresh();
        pocknix.refresh();
    }

    Component.onCompleted: if (startPage === "leds") {
        pageStack.push(Qt.resolvedUrl("picnic/StickLedsPage.qml"));
    }
}
