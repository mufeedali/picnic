// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QObject>
#include <QTimer>

// Picnic: a controller drives keyboard focus while the app is active. Up/down = Tab,
// left/right = arrows, A presses, B = Escape, the shoulders change tab.
class GamepadNavigator : public QObject
{
    Q_OBJECT

public:
    enum class Action { Previous, Next, Left, Right, Activate, Back, PageBack, PageForward };

    explicit GamepadNavigator(QObject *parent = nullptr);
    ~GamepadNavigator() override;

Q_SIGNALS:
    // After every Tab move: the window scrolls the focused control into view.
    void focusMoved();
    // A shoulder button: -1 or +1 tab.
    void pageRequested(int step);

private:
    void trigger(Action action);
    void resume();
    void poll();
    void press(int direction, bool down);
    void repeat();
    bool sendKey(int key, Qt::KeyboardModifiers modifiers = Qt::NoModifier);

    bool m_ready = false;
    QTimer m_poll;
    QTimer m_repeat;
    // The held direction (an Action), or -1.
    int m_held = -1;
    // Stick directions past the threshold, so a held stick acts like a held d-pad.
    int m_stickX = 0;
    int m_stickY = 0;
};
