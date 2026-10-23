// pocknix-powermenud — keeps Plasma's power menu (ksmserver-logout-greeter) loaded, so a long press
// shows it at once instead of after the program's ~1.2 s cold start, and buzzes when the power
// key has been held long enough to open it.
//
// The greeter is a D-Bus activated service that exits after each use: started here it claims
// org.kde.LogoutPrompt and idles until PowerDevil asks for the menu, and it is restarted after it
// exits so the next press finds it loaded again. The long-press buzz mirrors KWin's 1000 ms
// power-key long-press timer and goes through feedbackd, so it follows the haptics settings.
// Everything blocks in poll(): no wake-ups while idle.
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/signalfd.h>
#include <sys/timerfd.h>
#include <sys/wait.h>
#include <systemd/sd-bus.h>
#include <time.h>
#include <unistd.h>

#ifndef GREETER
#define GREETER "/usr/lib/ksmserver-logout-greeter"
#endif
#define POWER_KEY_NAME "pmic_pwrkey"
#define LONG_PRESS_MS 1000 // KWin's power-key long-press timer
#define BUZZ_MS 40
#define BUZZ_MAGNITUDE 0.8
#define QUICK_EXIT_S 3 // a greeter that dies this soon is failing, not being used
#define MAX_BACKOFF_S 30

static pid_t child = -1;
static time_t child_started;
static int quick_exits;

static long monotonic_s(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return ts.tv_sec;
}

static void arm(int tfd, long ms) {
    struct itimerspec its = {0};
    its.it_value.tv_sec = ms / 1000;
    its.it_value.tv_nsec = (ms % 1000) * 1000000L;
    timerfd_settime(tfd, 0, &its, NULL); // all-zero disarms
}

static void start_greeter(void) {
    pid_t pid = fork();
    if (pid < 0) {
        perror("pocknix-powermenud: fork");
        return;
    }
    if (pid == 0) {
        sigset_t none;
        sigemptyset(&none);
        sigprocmask(SIG_SETMASK, &none, NULL);
        execl(GREETER, GREETER, (char *)NULL);
        perror("pocknix-powermenud: exec " GREETER);
        _exit(127);
    }
    child = pid;
    child_started = monotonic_s();
}

// The power key's evdev node, matched by name; -1 if absent (the menu is still kept loaded).
static int open_power_key(void) {
    DIR *d = opendir("/dev/input");
    struct dirent *e;
    int found = -1;

    if (!d)
        return -1;
    while (found < 0 && (e = readdir(d))) {
        char path[300], name[64] = "";
        int fd;

        if (strncmp(e->d_name, "event", 5))
            continue;
        snprintf(path, sizeof(path), "/dev/input/%s", e->d_name);
        fd = open(path, O_RDONLY | O_CLOEXEC | O_NONBLOCK);
        if (fd < 0)
            continue;
        if (ioctl(fd, EVIOCGNAME(sizeof(name) - 1), name) >= 0 && !strcmp(name, POWER_KEY_NAME))
            found = fd;
        else
            close(fd);
    }
    closedir(d);
    return found;
}

static void buzz(sd_bus **bus) {
    sd_bus_message *m = NULL, *reply = NULL;
    sd_bus_error err = SD_BUS_ERROR_NULL;
    int r;

    if (!*bus && sd_bus_open_user(bus) < 0) {
        *bus = NULL;
        return;
    }
    r = sd_bus_message_new_method_call(*bus, &m, "org.sigxcpu.Feedback", "/org/sigxcpu/Feedback",
                                       "org.sigxcpu.Feedback.Haptic", "Vibrate");
    if (r >= 0)
        r = sd_bus_message_append(m, "s", "pocknix-powermenud");
    if (r >= 0)
        r = sd_bus_message_append(m, "a(du)", 1, BUZZ_MAGNITUDE, (uint32_t)BUZZ_MS);
    if (r >= 0)
        r = sd_bus_call(*bus, m, 500 * 1000, &err, &reply);
    if (r < 0)
        fprintf(stderr, "pocknix-powermenud: vibrate failed: %s\n", err.message ? err.message : strerror(-r));
    sd_bus_error_free(&err);
    sd_bus_message_unref(reply);
    sd_bus_message_unref(m);
}

int main(void) {
    sigset_t mask;
    int sfd, press_tfd, restart_tfd, key;
    sd_bus *bus = NULL;

    sigemptyset(&mask);
    sigaddset(&mask, SIGCHLD);
    sigaddset(&mask, SIGTERM);
    sigaddset(&mask, SIGINT);
    sigprocmask(SIG_BLOCK, &mask, NULL);
    sfd = signalfd(-1, &mask, SFD_CLOEXEC);
    press_tfd = timerfd_create(CLOCK_MONOTONIC, TFD_CLOEXEC);
    restart_tfd = timerfd_create(CLOCK_MONOTONIC, TFD_CLOEXEC);
    if (sfd < 0 || press_tfd < 0 || restart_tfd < 0) {
        perror("pocknix-powermenud: setup");
        return 1;
    }

    key = open_power_key();
    if (key < 0)
        fprintf(stderr, "pocknix-powermenud: no %s input device, long-press buzz disabled\n", POWER_KEY_NAME);
    start_greeter();

    for (;;) {
        struct pollfd pfd[4] = {
            {.fd = sfd, .events = POLLIN},
            {.fd = press_tfd, .events = POLLIN},
            {.fd = restart_tfd, .events = POLLIN},
            {.fd = key, .events = POLLIN},
        };
        uint64_t ticks;

        if (poll(pfd, key >= 0 ? 4 : 3, -1) < 0) {
            if (errno == EINTR)
                continue;
            perror("pocknix-powermenud: poll");
            break;
        }

        if (pfd[0].revents & POLLIN) {
            struct signalfd_siginfo si;
            if (read(sfd, &si, sizeof(si)) == sizeof(si)) {
                if (si.ssi_signo == SIGCHLD) {
                    pid_t pid;
                    while ((pid = waitpid(-1, NULL, WNOHANG)) > 0) {
                        if (pid != child)
                            continue;
                        child = -1;
                        // Used and dismissed: reload now. Dying on start (say the D-Bus name is
                        // held by an instance PowerDevil activated meanwhile): back off.
                        if (monotonic_s() - child_started < QUICK_EXIT_S) {
                            long s = 1L << (quick_exits < 5 ? quick_exits : 5);
                            quick_exits++;
                            arm(restart_tfd, (s > MAX_BACKOFF_S ? MAX_BACKOFF_S : s) * 1000);
                        } else {
                            quick_exits = 0;
                            arm(restart_tfd, 100);
                        }
                    }
                } else {
                    if (child > 0) {
                        kill(child, SIGTERM);
                        waitpid(child, NULL, 0);
                    }
                    sd_bus_flush_close_unref(bus);
                    return 0;
                }
            }
        }

        if ((pfd[2].revents & POLLIN) && read(restart_tfd, &ticks, sizeof(ticks)) > 0 && child < 0)
            start_greeter();

        if ((pfd[1].revents & POLLIN) && read(press_tfd, &ticks, sizeof(ticks)) > 0)
            buzz(&bus);

        if (key >= 0 && (pfd[3].revents & (POLLERR | POLLHUP))) {
            close(key);
            key = -1;
            arm(press_tfd, 0);
        } else if (key >= 0 && (pfd[3].revents & POLLIN)) {
            struct input_event ev[16];
            ssize_t n = read(key, ev, sizeof(ev));
            for (ssize_t i = 0; n > 0 && i < n / (ssize_t)sizeof(ev[0]); i++) {
                if (ev[i].type != EV_KEY || ev[i].code != KEY_POWER)
                    continue;
                if (ev[i].value == 1)
                    arm(press_tfd, LONG_PRESS_MS);
                else if (ev[i].value == 0)
                    arm(press_tfd, 0);
            }
        }
    }
    return 1;
}
