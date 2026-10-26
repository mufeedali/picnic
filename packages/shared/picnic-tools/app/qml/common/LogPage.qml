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

    padding: 0

    // Leaving would end the command half way (pacman included).
    onBackRequested: (event) => event.accepted = task.running

    actions: [
        Kirigami.Action {
            text: i18n("Stop")
            icon.name: "process-stop"
            visible: task.running
            onTriggered: task.stop()
        },
        Kirigami.Action {
            text: i18n("Close")
            icon.name: "dialog-close"
            visible: !task.running
            onTriggered: applicationWindow().pageStack.layers.pop()
        }
    ]

    Task {
        id: task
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
            visible: !task.running
            position: Kirigami.InlineMessage.Header
            type: task.exitCode === 0 ? Kirigami.MessageType.Positive : Kirigami.MessageType.Error
            text: task.exitCode === 0 ? i18n("Done.") : i18n("Failed (exit code %1). The output below says why.", task.exitCode)
            actions: Kirigami.Action {
                text: i18n("Close")
                icon.name: "dialog-close"
                onTriggered: applicationWindow().pageStack.layers.pop()
            }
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
                text: task.output
                // Follow the output unless scrolled up to read.
                onTextChanged: if (scroll.QQC2.ScrollBar.vertical.position + scroll.QQC2.ScrollBar.vertical.size > 0.95) {
                    cursorPosition = length;
                }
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
