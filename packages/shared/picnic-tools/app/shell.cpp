// SPDX-License-Identifier: GPL-2.0-or-later
#include "shell.h"

#include <QRegularExpression>
#include <QStandardPaths>

void Shell::run(const QStringList &argv, const QJSValue &callback)
{
    if (argv.isEmpty()) {
        return;
    }
    auto *process = new QProcess(this);
    auto done = [process, callback](int code) {
        if (callback.isCallable()) {
            callback.call({code, QString::fromUtf8(process->readAllStandardOutput()),
                           QString::fromUtf8(process->readAllStandardError())});
        }
        process->deleteLater();
    };
    connect(process, &QProcess::finished, this, [done](int code, QProcess::ExitStatus status) {
        done(status == QProcess::NormalExit ? code : -1);
    });
    connect(process, &QProcess::errorOccurred, this, [process, done](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            done(-1);
        }
    });
    process->start(argv.first(), argv.mid(1));
}

bool Shell::launch(const QStringList &argv)
{
    return !argv.isEmpty() && QProcess::startDetached(argv.first(), argv.mid(1));
}

bool Shell::have(const QString &program) const
{
    return !QStandardPaths::findExecutable(program).isEmpty();
}

QString Shell::env(const QString &name) const
{
    return qEnvironmentVariable(name.toUtf8().constData());
}

Task::Task(QObject *parent)
    : QObject(parent)
{
    m_process.setProcessChannelMode(QProcess::MergedChannels);
    connect(&m_process, &QProcess::readyReadStandardOutput, this, [this]() {
        append(m_process.readAllStandardOutput());
    });
    connect(&m_process, &QProcess::stateChanged, this, &Task::runningChanged);
    connect(&m_process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        m_exitCode = status == QProcess::NormalExit ? code : -1;
        if (!m_line.isEmpty()) {
            m_output += m_line + QLatin1Char('\n');
            m_line.clear();
        }
        Q_EMIT outputChanged();
        Q_EMIT finished(m_exitCode);
    });
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            m_output += QStringLiteral("Could not start %1\n").arg(m_command.value(0));
            m_exitCode = -1;
            Q_EMIT outputChanged();
            Q_EMIT finished(m_exitCode);
        }
    });
}

bool Task::running() const
{
    return m_process.state() != QProcess::NotRunning;
}

static QString shellQuote(const QString &arg)
{
    QString quoted = arg;
    quoted.replace(QLatin1Char('\''), QLatin1String("'\\''"));
    return QLatin1Char('\'') + quoted + QLatin1Char('\'');
}

void Task::start()
{
    if (running() || m_command.isEmpty()) {
        return;
    }
    m_output.clear();
    m_line.clear();
    m_exitCode = -1;
    Q_EMIT outputChanged();
    if (m_terminal) {
        QStringList quoted;
        for (const QString &arg : std::as_const(m_command)) {
            quoted << shellQuote(arg);
        }
        // util-linux script: -e passes the exit code through, -f flushes each write.
        m_process.start(QStringLiteral("script"),
                        {QStringLiteral("-qefc"), quoted.join(QLatin1Char(' ')), QStringLiteral("/dev/null")});
    } else {
        m_process.start(m_command.first(), m_command.mid(1));
    }
}

void Task::write(const QString &line)
{
    if (running()) {
        m_process.write((line + QLatin1Char('\n')).toUtf8());
    }
}

void Task::stop()
{
    if (running()) {
        m_process.terminate();
    }
}

void Task::append(const QByteArray &data)
{
    // Colours and cursor moves out; a bare \r (a progress bar redrawing) starts the line over.
    static const QRegularExpression escapes(QStringLiteral("\x1b(\\[[0-9;?]*[ -/]*[@-~]|\\][^\x07]*\x07|[()][0-9A-B])"));
    QString text = QString::fromUtf8(data);
    text.remove(escapes);
    text.replace(QLatin1String("\r\n"), QLatin1String("\n"));
    for (const QChar c : std::as_const(text)) {
        if (c == QLatin1Char('\n')) {
            m_output += m_line + QLatin1Char('\n');
            m_line.clear();
        } else if (c == QLatin1Char('\r')) {
            m_line.clear();
        } else {
            m_line += c;
        }
    }
    Q_EMIT outputChanged();
}
