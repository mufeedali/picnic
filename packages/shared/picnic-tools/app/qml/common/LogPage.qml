// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.picnic.tools

// Runs one command and shows its output. A terminal command can ask questions: answers are
// typed below and sent as a line.
Kirigami.Page {
    id: page

    property alias command: task.command
    property alias terminal: task.terminal
    property var done

    readonly property var window: applicationWindow()

    padding: 0

    // No Stop and no leaving: these commands (pacman, bootloader writes) must not end half way.
    onBackRequested: (event) => event.accepted = task.running

    actions: [
        Kirigami.Action {
            text: i18n("Close")
            icon.name: "dialog-close"
            visible: task.ended
            onTriggered: page.window.pageStack.layers.pop()
        }
    ]

    Task {
        id: task
        onRunningChanged: page.window.runningTasks += task.running ? 1 : -1
        onOutputChanged: {
            const flick = scroll.contentItem as Flickable;
            // Follow the output unless scrolled up to read; decided before the text grows.
            const following = flick.contentY + flick.height >= flick.contentHeight - Kirigami.Units.gridUnit;
            log.text = task.output;
            if (following) {
                log.cursorPosition = log.length;
            }
        }
        onFinished: (code) => {
            if (page.done) {
                page.done(code, task.output);
            }
        }
    }

    Component.onCompleted: task.start()

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: task.ended
            position: Kirigami.InlineMessage.Header
            type: task.exitCode === 0 ? Kirigami.MessageType.Positive : Kirigami.MessageType.Error
            text: task.exitCode === 0 ? i18n("Done.") : i18n("Failed (exit code %1). The output below says why.", task.exitCode)
        }

        QQC2.ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true

            QQC2.TextArea {
                id: log
                readOnly: true
                wrapMode: TextEdit.Wrap
                font.family: "monospace"
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            visible: task.terminal && task.running

            QQC2.TextField {
                id: answer
                Layout.fillWidth: true
                placeholderText: i18n("Answer, if it asks for one")
                onAccepted: send.clicked()
            }
            QQC2.Button {
                id: send
                text: i18n("Send")
                icon.name: "document-send"
                onClicked: {
                    task.write(answer.text);
                    answer.clear();
                }
            }
        }
    }
}
