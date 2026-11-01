// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QObject>
#include <QTimer>

// Controller to keyboard focus while the app is active: up/down = Tab, left/right adjust,
// A presses, B goes back.
class GamepadNavigator : public QObject
{
    Q_OBJECT

public:
    enum class Action { Previous, Next, Left, Right, Activate, Back };

    explicit GamepadNavigator(QObject *parent = nullptr);
    ~GamepadNavigator() override;

    // What a button does, also for driving the app without a pad.
    void trigger(Action action);

Q_SIGNALS:
    // B with nothing to close: the window goes back a page.
    void backRequested();
    // After every move: the window scrolls the focused control into view.
    void focusMoved();

private:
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
