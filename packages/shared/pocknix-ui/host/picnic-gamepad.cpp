// SPDX-License-Identifier: GPL-2.0-or-later
#include "picnic-gamepad.h"

#include <QGuiApplication>
#include <QKeyEvent>
#include <QWindow>

#include <SDL3/SDL.h>

namespace
{
constexpr int pollMs = 16;
constexpr int firstRepeatMs = 400;
constexpr int repeatMs = 120;
// Half a stick's travel counts as a press.
constexpr int stickThreshold = 16384;
}

GamepadNavigator::GamepadNavigator(QObject *parent)
    : QObject(parent)
{
    // The app decides when to listen (only while it is the active one); SDL must not stop
    // events for being in the background, nor take SIGTERM/SIGINT from Qt's normal exit.
    SDL_SetHint(SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS, "1");
    SDL_SetHint(SDL_HINT_NO_SIGNAL_HANDLERS, "1");
    m_ready = SDL_Init(SDL_INIT_GAMEPAD);
    if (!m_ready) {
        qWarning("pocknix-ui: no controller support: %s", SDL_GetError());
        return;
    }

    m_poll.setInterval(pollMs);
    connect(&m_poll, &QTimer::timeout, this, &GamepadNavigator::poll);
    m_repeat.setSingleShot(true);
    connect(&m_repeat, &QTimer::timeout, this, &GamepadNavigator::repeat);

    // Polling only while active: no wakeups from a backgrounded app.
    auto follow = [this](Qt::ApplicationState state) {
        if (state == Qt::ApplicationActive) {
            resume();
            m_poll.start();
        } else {
            m_poll.stop();
            m_repeat.stop();
            m_held = -1;
        }
    };
    connect(qGuiApp, &QGuiApplication::applicationStateChanged, this, follow);
    follow(QGuiApplication::applicationState());
}

GamepadNavigator::~GamepadNavigator()
{
    if (m_ready) {
        SDL_Quit();
    }
}

// Input from while another window had focus (a game, say) is not for this app: drop it, so
// coming back does not replay presses onto whatever has focus.
void GamepadNavigator::resume()
{
    SDL_PumpEvents();
    SDL_FlushEvents(SDL_EVENT_JOYSTICK_AXIS_MOTION, SDL_EVENT_FINGER_DOWN - 1);
    m_stickX = 0;
    m_stickY = 0;
    // Flushing took any added events with it.
    int count = 0;
    if (SDL_JoystickID *ids = SDL_GetGamepads(&count)) {
        for (int i = 0; i < count; ++i) {
            if (!SDL_GetGamepadFromID(ids[i])) {
                SDL_OpenGamepad(ids[i]);
            }
        }
        SDL_free(ids);
    }
}

void GamepadNavigator::poll()
{
    SDL_Event event;
    while (SDL_PollEvent(&event)) {
        switch (event.type) {
        case SDL_EVENT_GAMEPAD_ADDED:
            if (!SDL_GetGamepadFromID(event.gdevice.which)) {
                SDL_OpenGamepad(event.gdevice.which);
            }
            break;
        case SDL_EVENT_GAMEPAD_REMOVED:
            if (SDL_Gamepad *pad = SDL_GetGamepadFromID(event.gdevice.which)) {
                SDL_CloseGamepad(pad);
            }
            break;
        case SDL_EVENT_GAMEPAD_BUTTON_DOWN:
        case SDL_EVENT_GAMEPAD_BUTTON_UP: {
            const bool down = event.type == SDL_EVENT_GAMEPAD_BUTTON_DOWN;
            switch (event.gbutton.button) {
            case SDL_GAMEPAD_BUTTON_DPAD_UP:
                press(int(Action::Previous), down);
                break;
            case SDL_GAMEPAD_BUTTON_DPAD_DOWN:
                press(int(Action::Next), down);
                break;
            case SDL_GAMEPAD_BUTTON_DPAD_LEFT:
                press(int(Action::Left), down);
                break;
            case SDL_GAMEPAD_BUTTON_DPAD_RIGHT:
                press(int(Action::Right), down);
                break;
            case SDL_GAMEPAD_BUTTON_SOUTH:
                if (down) {
                    trigger(Action::Activate);
                }
                break;
            case SDL_GAMEPAD_BUTTON_EAST:
                if (down) {
                    trigger(Action::Back);
                }
                break;
            case SDL_GAMEPAD_BUTTON_LEFT_SHOULDER:
                if (down) {
                    trigger(Action::PageBack);
                }
                break;
            case SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER:
                if (down) {
                    trigger(Action::PageForward);
                }
                break;
            }
            break;
        }
        case SDL_EVENT_GAMEPAD_AXIS_MOTION: {
            const int value = event.gaxis.value;
            const int dir = value > stickThreshold ? 1 : value < -stickThreshold ? -1 : 0;
            if (event.gaxis.axis == SDL_GAMEPAD_AXIS_LEFTY && dir != m_stickY) {
                if (m_stickY) {
                    press(int(m_stickY > 0 ? Action::Next : Action::Previous), false);
                }
                m_stickY = dir;
                if (dir) {
                    press(int(dir > 0 ? Action::Next : Action::Previous), true);
                }
            } else if (event.gaxis.axis == SDL_GAMEPAD_AXIS_LEFTX && dir != m_stickX) {
                if (m_stickX) {
                    press(int(m_stickX > 0 ? Action::Right : Action::Left), false);
                }
                m_stickX = dir;
                if (dir) {
                    press(int(dir > 0 ? Action::Right : Action::Left), true);
                }
            }
            break;
        }
        }
    }
}

// A held direction repeats, like a held arrow key.
void GamepadNavigator::press(int direction, bool down)
{
    if (down) {
        m_held = direction;
        trigger(Action(direction));
        m_repeat.start(firstRepeatMs);
    } else if (m_held == direction) {
        m_held = -1;
        m_repeat.stop();
    }
}

void GamepadNavigator::repeat()
{
    if (m_held >= 0) {
        trigger(Action(m_held));
        m_repeat.start(repeatMs);
    }
}

void GamepadNavigator::trigger(Action action)
{
    switch (action) {
    case Action::Previous:
        sendKey(Qt::Key_Backtab, Qt::ShiftModifier);
        Q_EMIT focusMoved();
        break;
    case Action::Next:
        sendKey(Qt::Key_Tab);
        Q_EMIT focusMoved();
        break;
    case Action::Left:
        sendKey(Qt::Key_Left);
        break;
    case Action::Right:
        sendKey(Qt::Key_Right);
        break;
    case Action::Activate:
        sendKey(Qt::Key_Space);
        break;
    case Action::Back:
        // Escape closes an open sheet or menu.
        sendKey(Qt::Key_Escape);
        break;
    case Action::PageBack:
        Q_EMIT pageRequested(-1);
        break;
    case Action::PageForward:
        Q_EMIT pageRequested(1);
        break;
    }
}

// A press and release to the focused window; true when something took the press.
bool GamepadNavigator::sendKey(int key, Qt::KeyboardModifiers modifiers)
{
    QWindow *window = QGuiApplication::focusWindow();
    if (!window) {
        return false;
    }
    QKeyEvent press(QEvent::KeyPress, key, modifiers);
    QCoreApplication::sendEvent(window, &press);
    QKeyEvent release(QEvent::KeyRelease, key, modifiers);
    QCoreApplication::sendEvent(window, &release);
    return press.isAccepted();
}
