// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QJSValue>
#include <QObject>
#include <QProcess>
#include <QQmlEngine>
#include <QStringDecoder>

// One-shot commands for QML: run(argv, callback(exitCode, stdout, stderr)).
class Shell : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

public:
    using QObject::QObject;

    Q_INVOKABLE void run(const QStringList &argv, const QJSValue &callback = QJSValue());
    // Started on its own, outliving this app (another app's window).
    Q_INVOKABLE bool launch(const QStringList &argv);
    Q_INVOKABLE bool have(const QString &program) const;
    Q_INVOKABLE QString env(const QString &name) const;
};

// A long command shown as it runs; it cannot be stopped (pacman, bootloader writes). With
// terminal set it runs under a pseudo-terminal, so read -p prompts appear and write() answers.
class Task : public QObject
{
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(QStringList command MEMBER m_command NOTIFY commandChanged)
    Q_PROPERTY(bool terminal MEMBER m_terminal NOTIFY terminalChanged)
    Q_PROPERTY(bool running READ running NOTIFY runningChanged)
    Q_PROPERTY(int exitCode READ exitCode NOTIFY finished)
    Q_PROPERTY(bool ended READ ended NOTIFY finished)
    Q_PROPERTY(QString output READ output NOTIFY outputChanged)

public:
    explicit Task(QObject *parent = nullptr);
    ~Task() override;

    bool running() const;
    int exitCode() const { return m_exitCode; }
    bool ended() const { return m_ended; }
    QString output() const { return m_output + m_line; }

    Q_INVOKABLE void start();
    Q_INVOKABLE void write(const QString &line);

Q_SIGNALS:
    void commandChanged();
    void terminalChanged();
    void runningChanged();
    void outputChanged();
    void finished(int exitCode);

private:
    void append(const QByteArray &data);
    void end(int exitCode);

    QProcess m_process;
    QStringList m_command;
    bool m_terminal = false;
    int m_exitCode = -1;
    bool m_ended = false;
    bool m_wasRunning = false;
    QString m_output;
    QString m_line;
    // A multi-byte character or escape sequence split across two reads.
    QStringDecoder m_decoder{QStringDecoder::Utf8};
    QString m_carry;
};
