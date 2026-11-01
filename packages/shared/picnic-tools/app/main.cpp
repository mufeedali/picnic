// SPDX-License-Identifier: GPL-2.0-or-later
#include <QApplication>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQuickStyle>
#include <QQuickWindow>

#include <KAboutData>
#include <KDBusService>
#include <KLocalizedQmlContext>
#include <KLocalizedString>

#include "gamepad.h"

int main(int argc, char *argv[])
{
    QApplication app(argc, argv);
    KLocalizedString::setApplicationDomain("picnic-tools");

    KAboutData about(QStringLiteral("picnic-tools"), i18n("Picnic Tools"), QStringLiteral("0.1.0"),
                     i18n("Device and system settings for Picnic"), KAboutLicense::GPL_V2);
    about.setDesktopFileName(QStringLiteral("picnic-tools"));
    KAboutData::setApplicationData(about);
    QApplication::setWindowIcon(QIcon::fromTheme(QStringLiteral("preferences-system")));

    if (qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE")) {
        QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));
    }

    // One window: a second launch (the quick setting again) raises this one. Without a session
    // bus every launch is its own window.
    KDBusService service(KDBusService::Unique | KDBusService::NoExitOnFailure);

    QQmlApplicationEngine engine;
    KLocalization::setupLocalizedContext(&engine);
    // picnic-tools --leds opens on the stick LEDs (the quick setting's long press).
    engine.setInitialProperties({{QStringLiteral("startPage"),
                                  app.arguments().contains(QStringLiteral("--leds")) ? QStringLiteral("leds") : QString()}});
    engine.loadFromModule("org.picnic.tools", "Main");
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }

    QObject *window = engine.rootObjects().first();
    QObject::connect(&service, &KDBusService::activateRequested, window, [window](const QStringList &arguments) {
        if (arguments.contains(QStringLiteral("--leds"))) {
            QMetaObject::invokeMethod(window, "openLeds");
        }
        if (auto *quickWindow = qobject_cast<QQuickWindow *>(window)) {
            quickWindow->show();
            quickWindow->raise();
            quickWindow->requestActivate();
        }
    });
    GamepadNavigator gamepad;
    QObject::connect(&gamepad, &GamepadNavigator::backRequested, window, [window]() {
        QMetaObject::invokeMethod(window, "goBack");
    });
    QObject::connect(&gamepad, &GamepadNavigator::focusMoved, window, [window]() {
        QMetaObject::invokeMethod(window, "ensureFocusVisible");
    });
    return app.exec();
}
