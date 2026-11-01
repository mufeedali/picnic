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
    // No stdin: a tool that waits for input would hang here forever.
    process->setStandardInputFile(QProcess::nullDevice());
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
    // Starting -> Running is no change to running().
    connect(&m_process, &QProcess::stateChanged, this, [this]() {
        if (running() != m_wasRunning) {
            m_wasRunning = running();
            Q_EMIT runningChanged();
        }
    });
    connect(&m_process, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        end(status == QProcess::NormalExit ? code : -1);
    });
    connect(&m_process, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart) {
            m_output += QStringLiteral("Could not start %1\n").arg(m_command.value(0));
            end(-1);
        }
    });
}

// The app quitting mid-command: the process's last state change must not reach QML that is
// already being torn down.
Task::~Task()
{
    m_process.disconnect(this);
}

void Task::end(int exitCode)
{
    if (!m_line.isEmpty()) {
        m_output += m_line + QLatin1Char('\n');
        m_line.clear();
    }
    m_carry.clear();
    m_exitCode = exitCode;
    m_ended = true;
    Q_EMIT outputChanged();
    Q_EMIT finished(m_exitCode);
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
    m_carry.clear();
    m_decoder.resetState();
    m_exitCode = -1;
    m_ended = false;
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
        m_process.setStandardInputFile(QProcess::nullDevice());
        m_process.start(m_command.first(), m_command.mid(1));
    }
}

void Task::write(const QString &line)
{
    if (running()) {
        m_process.write((line + QLatin1Char('\n')).toUtf8());
    }
}

void Task::append(const QByteArray &data)
{
    // Colours and cursor moves out; a bare \r (a progress bar redrawing) starts the line over.
    static const QRegularExpression escapes(QStringLiteral("\x1b(\\[[0-9;?]*[ -/]*[@-~]|\\][^\x07]*\x07|[()][0-9A-B])"));
    QString text = m_carry + QString(m_decoder.decode(data));
    m_carry.clear();
    const qsizetype esc = text.lastIndexOf(QChar(0x1b));
    if (esc >= 0 && text.size() - esc < 64
        && !escapes.match(text, esc, QRegularExpression::NormalMatch, QRegularExpression::AnchorAtOffsetMatchOption).hasMatch()) {
        m_carry = text.mid(esc);
        text.truncate(esc);
    }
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
    // The page re-lays the whole log on every change: keep the last ~4000 lines' worth.
    constexpr qsizetype keep = 256 * 1024;
    if (m_output.size() > keep) {
        const qsizetype cut = m_output.indexOf(QLatin1Char('\n'), m_output.size() - keep);
        m_output.remove(0, cut < 0 ? m_output.size() - keep : cut + 1);
    }
    Q_EMIT outputChanged();
}
