#pragma once

#include <QCoreApplication>
#include <QObject>
#include <QtQml/qqmlregistration.h>

class Host : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(bool gamescope READ gamescope CONSTANT)
    // Picnic: what followed the app name, e.g. pocknix-tools --leds.
    Q_PROPERTY(QStringList arguments READ arguments CONSTANT)

public:
    using QObject::QObject;
    bool gamescope() const { return qEnvironmentVariableIsSet("GAMESCOPE_WAYLAND_DISPLAY"); }
    QStringList arguments() const { return QCoreApplication::arguments().mid(2); }
};
