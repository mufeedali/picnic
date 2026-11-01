// SPDX-License-Identifier: GPL-2.0-or-later
#include "watcher.h"

#include <QDir>
#include <QFileInfo>

FileWatcher::FileWatcher(QObject *parent)
    : QObject(parent)
{
    // One signal per burst: a write plus rename reports more than once.
    m_settle.setSingleShot(true);
    m_settle.setInterval(100);
    connect(&m_settle, &QTimer::timeout, this, [this]() {
        rewatch();
        Q_EMIT changed();
    });
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, &m_settle, qOverload<>(&QTimer::start));
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, &m_settle, qOverload<>(&QTimer::start));
}

void FileWatcher::setPath(const QString &path)
{
    if (path == m_path) {
        return;
    }
    m_path = path;
    rewatch();
    Q_EMIT pathChanged();
}

// The file itself catches in-place writes, its directory a replace; until the directory
// exists, the nearest ancestor that does.
void FileWatcher::rewatch()
{
    const QStringList watched = m_watcher.files() + m_watcher.directories();
    if (!watched.isEmpty()) {
        m_watcher.removePaths(watched);
    }
    if (m_path.isEmpty()) {
        return;
    }
    const QFileInfo file(m_path);
    if (file.exists()) {
        m_watcher.addPath(file.absoluteFilePath());
    }
    QString dir = file.absolutePath();
    while (!QFileInfo::exists(dir) && dir != QDir::rootPath()) {
        dir = QFileInfo(dir).absolutePath();
    }
    m_watcher.addPath(dir);
}
