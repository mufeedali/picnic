// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard

Kirigami.ApplicationWindow {
    id: root

    // "leds" opens on the stick LEDs (picnic-tools --leds).
    property string startPage
    // Log pages whose command still runs: closing the window would kill it half way.
    property int runningTasks: 0

    title: i18n("Picnic Tools")
    minimumWidth: Kirigami.Units.gridUnit * 18
    width: Kirigami.Units.gridUnit * 26
    height: Kirigami.Units.gridUnit * 40

    // Pages and sections act through these, so every confirmation and log looks the same.

    // One question at a time: a double tap must not open two, and with them run an action twice.
    property var openConfirm: null

    function confirm(title, text, okText, accepted) {
        if (openConfirm) {
            return;
        }
        const dialog = promptComponent.createObject(root, {title: title, subtitle: text, okText: okText});
        // Cleared on the answer, before the action runs: it may ask again (Try again).
        const done = () => openConfirm = null;
        dialog.accepted.connect(done);
        dialog.rejected.connect(done);
        dialog.closed.connect(done);
        dialog.accepted.connect(accepted);
        openConfirm = dialog;
        dialog.open();
    }

    function message(title, text) {
        promptComponent.createObject(root, {title: title, subtitle: text, okText: "", }).open();
    }

    // A long command in its own page; done(exitCode, output) once it ends.
    function runTask(title, command, terminal, done) {
        if (pageStack.layers.depth > 1) {
            return;
        }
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

    // pocknix-desktop-select list: name, label, "active" for the one desktop mode starts.
    function desktopRows(text) {
        return text.trim().split("\n").filter(l => l).map(l => {
            const f = l.split("\t");
            return {name: f[0], label: f[1], active: f[2] === "active"};
        });
    }

    // The last few lines of a failed command, for its error message.
    function tail(text, lines) {
        return text.trim().split("\n").slice(-(lines || 4)).join("\n");
    }

    // B on a controller with no dialog to close.
    function goBack() {
        pageStack.goBack();
    }

    // After a controller move: keep the focused control on screen.
    function ensureFocusVisible() {
        const item = activeFocusItem;
        let ancestor = item ? item.parent : null;
        while (ancestor && !(ancestor instanceof Flickable)) {
            ancestor = ancestor.parent;
        }
        const flick = ancestor as Flickable;
        if (!flick) {
            return;
        }
        const margin = Kirigami.Units.gridUnit;
        const top = item.mapToItem(flick.contentItem, 0, 0).y;
        const bottom = top + item.height;
        const maxY = Math.max(0, flick.contentHeight - flick.height);
        if (top - margin < flick.contentY) {
            flick.contentY = Math.max(0, top - margin);
        } else if (bottom + margin > flick.contentY + flick.height) {
            flick.contentY = Math.min(maxY, bottom + margin - flick.height);
        }
    }

    // A page from the home screen opens right after it. push() inserts after the current page,
    // which in two columns can be the one beside home: a second copy would stack up.
    function openPage(url, properties) {
        pageStack.currentIndex = 0;
        return pageStack.push(Qt.resolvedUrl(url), properties || {});
    }

    // The stick LEDs page, or the one already open (the home button again, picnic-tools --leds).
    function openLeds() {
        if (pageStack.layers.depth > 1) {
            return;
        }
        for (let i = 0; i < pageStack.depth; ++i) {
            if (pageStack.get(i).objectName === "stickLeds") {
                pageStack.currentIndex = i;
                return;
            }
        }
        openPage("picnic/StickLedsPage.qml");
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
        pocknix.refresh();
    }

    onClosing: (close) => {
        if (runningTasks > 0) {
            close.accepted = false;
            showPassiveNotification(i18n("Wait for it to finish: closing now would stop it half way."));
        }
    }

    Component.onCompleted: if (startPage === "leds") {
        openLeds();
    }
}
