// SPDX-License-Identifier: GPL-2.0-or-later
#include "watcher.h"

#include <QFileInfo>

FileWatcher::FileWatcher(QObject *parent)
    : QObject(parent)
{
    // One signal per burst: a write plus rename reports more than once.
    m_settle.setSingleShot(true);
    m_settle.setInterval(100);
    connect(&m_settle, &QTimer::timeout, this, &FileWatcher::changed);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, &m_settle, qOverload<>(&QTimer::start));
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, &m_settle, qOverload<>(&QTimer::start));
}

void FileWatcher::setPath(const QString &path)
{
    if (path == m_path) {
        return;
    }
    if (!m_watcher.files().isEmpty()) {
        m_watcher.removePaths(m_watcher.files());
    }
    if (!m_watcher.directories().isEmpty()) {
        m_watcher.removePaths(m_watcher.directories());
    }
    m_path = path;
    if (!path.isEmpty()) {
        m_watcher.addPath(QFileInfo(path).absolutePath());
    }
    Q_EMIT pathChanged();
}
