// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard
import org.picnic.tools

// Everything Pocknix Tools did, over the same Pocknix CLIs. Every privileged step is a pkexec
// of a program whose own package ships its polkit rule (the session has no polkit agent).
ColumnLayout {
    id: section

    property bool sshOn: false
    property bool shareInstalled: false
    property bool shareOn: false
    property bool layerInstalled: false
    property bool plasmaInstalled: false
    property var desktops: []
    property var emulators: []
    property string mode: ""
    property bool internalCandidate: false
    property var abl: ({})

    spacing: 0

    readonly property var window: applicationWindow()

    // One shell line per status that has no CLI of its own (copied from pocknix-tools).
    readonly property string modeScript: "if grep -q '^\\[pocknix-base\\]' /etc/pacman.conf; then echo locked; "
        + "elif grep -q '^\\[core\\]' /etc/pacman.conf; then echo rolling; else echo unknown; fi"
    readonly property string internalScript: "[ -r /usr/lib/pocknix/device.conf ] && . /usr/lib/pocknix/device.conf; "
        + "[ -r /etc/pocknix/device.conf ] && . /etc/pocknix/device.conf; "
        + "disk=${POCKNIX_INTERNAL_DISK:-/dev/sda}; lbl=${POCKNIX_ROOT_LABEL:-POCKNIX_ROOT}; "
        + "part=$(lsblk -rpno NAME,PARTLABEL \"$disk\" 2>/dev/null | awk -v l=\"$lbl\" '$2==l{print $1}' | head -1); "
        + "[ -n \"$part\" ] && [ \"$(findmnt -no SOURCE / | sed 's/\\[.*//')\" != \"$part\" ]"
    readonly property string addressesScript: "ip -4 -o addr show scope global 2>/dev/null | awk '{split($4,a,\"/\"); printf \"%s \", a[1]}'"

    // Refreshes overlap (a returning window, an action's end): only the newest one's answers count.
    property int generation: 0
    // Privileged on/off calls in flight: their switches wait, or a second tap repeats the call.
    property int busy: 0

    function refresh() {
        const gen = ++generation;
        const latest = (f) => (...args) => {
            if (gen === generation) {
                f(...args);
            }
        };
        Shell.run(["pocknix-ssh", "status"], latest((c, out) => sshOn = window.keyValues(out).state === "on"));
        Shell.run(["pocknix-share", "status"], latest((c, out) => {
            const kv = window.keyValues(out);
            shareInstalled = kv.installed === "yes";
            shareOn = kv.state === "on";
        }));
        Shell.run(["pocknix-layer", "status"], latest((c, out) => layerInstalled = window.keyValues(out).installed === "yes"));
        Shell.run(["pocknix-layer", "status", "desktop-plasma"],
                  latest((c, out) => plasmaInstalled = window.keyValues(out).installed === "yes"));
        Shell.run(["pocknix-desktop-select", "list"], latest((c, out) => desktops = c === 0 ? window.desktopRows(out) : []));
        Shell.run(["pocknix-roms-init", "--list"], latest((c, out) => {
            emulators = c === 0 ? out.trim().split("\n").filter(l => l).map(l => {
                const f = l.split("\t");
                return {name: f[0], label: f[1]};
            }) : [];
        }));
        Shell.run(["sh", "-c", modeScript], latest((c, out) => mode = out.trim()));
        Shell.run(["sh", "-c", internalScript], latest((c) => internalCandidate = c === 0));
    }

    // A root GPT scan: at start and after a bootloader run, not on every return to the window.
    function refreshAbl() {
        Shell.run(["pkexec", "/usr/bin/pocknix-update-abl", "--status"], (c, out) => abl = window.keyValues(out));
    }

    Component.onCompleted: {
        refresh();
        refreshAbl();
    }

    // pkexec <argv>, then ok(output) or an error naming what failed.
    function privileged(argv, failure, ok) {
        busy += 1;
        Shell.run(["pkexec"].concat(argv), (code, out, err) => {
            busy -= 1;
            refresh();
            if (code === 0) {
                if (ok) {
                    ok(out);
                }
            } else {
                window.message(failure, window.tail(out + err, 3));
            }
        });
    }

    function withAddresses(then) {
        Shell.run(["sh", "-c", addressesScript], (c, out) => then(out.trim().split(" ").filter(a => a)));
    }

    // --- remote access and sharing ----------------------------------------------------------

    function toggleSsh() {
        if (sshOn) {
            privileged(["/usr/bin/pocknix-ssh", "off"], i18n("Could not turn remote access off"),
                       () => window.showPassiveNotification(i18n("Remote access is off.")));
            return;
        }
        window.confirm(i18n("Allow SSH logins?"),
            i18n("Anyone on the same network can then log in with an account password, and Pocknix ships a well-known default one. If you have not changed it, do that first: open Konsole and run passwd (then sudo passwd root).\n\nIt stays on, across reboots, until you turn it off here."),
            i18n("Turn on"), () => privileged(["/usr/bin/pocknix-ssh", "on"], i18n("Could not turn remote access on"), () => {
                withAddresses(addrs => window.message(i18n("Remote access is on"),
                    addrs.length ? i18n("Log in as %1 at %2.", Shell.env("USER"), addrs.join(", "))
                                 : i18n("Log in as %1.", Shell.env("USER"))));
            }));
    }

    function toggleShare() {
        if (shareOn) {
            privileged(["/usr/bin/pocknix-share", "off"], i18n("Could not turn file sharing off"),
                       () => window.showPassiveNotification(i18n("File sharing is off.")));
            return;
        }
        if (!shareInstalled) {
            // Download before the warning, or the user agrees to the trade and hits a dead end.
            window.confirm(i18n("Install Samba?"), i18n("File sharing needs Samba, which is not installed (7.4 MB download)."),
                i18n("Install"), () => window.runTask(i18n("Installing Samba"), ["pkexec", "/usr/bin/pocknix-share", "install"], true,
                    (code) => {
                        refresh();
                        if (code === 0) {
                            confirmShare();
                        }
                    }));
            return;
        }
        confirmShare();
    }

    function confirmShare() {
        window.confirm(i18n("Share the home folder?"),
            i18n("Anyone on the same network can then read and write every file in it: your games, saves and emulator settings, but also your Steam login and SSH keys. There is no password.\n\nOnly turn this on at home. It stays on, across reboots, until you turn it off here."),
            i18n("Share"), () => privileged(["/usr/bin/pocknix-share", "on"], i18n("Could not turn file sharing on"), () => {
                withAddresses(addrs => window.message(i18n("File sharing is on"),
                    i18n("On another computer, open smb://pocknix.local%1 and connect as Guest; there is no password.",
                         addrs.length ? i18n(" (or smb://%1)", addrs[0]) : "")));
            }));
    }

    // --- emulation ----------------------------------------------------------------------------

    function toggleLayer() {
        if (layerInstalled) {
            window.confirm(i18n("Remove the emulation layer?"),
                i18n("ES-DE, RetroArch and the standalone emulators are uninstalled. Your ROMs, BIOS files, saves and emulator settings are kept, so installing the layer again brings everything back as it was.\n\nClose ES-DE and any emulator first. Their Steam tiles are removed with them."),
                i18n("Remove"), () => window.runTask(i18n("Removing the emulation layer"),
                    ["pkexec", "/usr/bin/pocknix-layer", "remove"], true, () => refresh()));
            return;
        }
        window.confirm(i18n("Install the emulation layer?"),
            i18n("ES-DE and the emulators. This is a large download and runs a full system update first. Everything is ready to use afterwards; no restart needed."),
            i18n("Install"), () => window.runTask(i18n("Installing the emulation layer"),
                ["pkexec", "/usr/bin/pocknix-layer", "install"], true, (code) => {
                    refresh();
                    if (code === 0) {
                        Shell.run(["sh", "-c", "for f in /usr/share/pocknix-emulation/steam/*.conf; do [ -e \"$f\" ] && basename \"$f\" .conf; done"],
                                  (c, out) => addTiles(out.trim().split("\n").filter(n => n)));
                    }
                }));
    }

    // pocknix-tiles exits 3 while Steam cannot take tiles and 4 without a Steam account.
    function addTiles(names) {
        if (!names.length) {
            return;
        }
        Shell.run(["pocknix-tiles", "enable"].concat(names), (code, out, err) => {
            if (code === 0) {
                window.message(i18n("Emulation layer installed"), i18n("ES-DE and the emulators are in the app menu and in your Steam library."));
            } else if (code === 3) {
                window.confirm(i18n("Steam cannot take new tiles right now"),
                    i18n("Wait for Steam to finish starting, or close it (Steam menu, Exit), then try again."),
                    i18n("Try again"), () => addTiles(names));
            } else if (code === 4) {
                window.confirm(i18n("Steam has no account on this device yet"),
                    i18n("Sign in to Steam, then try again."), i18n("Try again"), () => addTiles(names));
            } else {
                window.message(i18n("Steam tiles were not added"),
                    i18n("The emulation layer is installed. To add the tiles later, run in Konsole:\npocknix-tiles enable %1\n\n%2",
                         names.join(" "), window.tail(out + err, 3)));
            }
        });
    }

    // --- desktop ------------------------------------------------------------------------------

    function togglePlasma() {
        if (plasmaInstalled) {
            // Removing the shell this session runs on leaves kwin with nothing to show.
            if (Shell.env("DESKTOP_SESSION") === "plasma") {
                window.message(i18n("Desktop Plasma is in use"),
                    i18n("Switch to Plasma Mobile first (Desktop), then remove it from there."));
                return;
            }
            window.confirm(i18n("Remove desktop Plasma?"),
                i18n("Plasma Mobile stays as the desktop. Your desktop Plasma settings are kept, so installing it again brings them back."),
                i18n("Remove"), () => window.runTask(i18n("Removing desktop Plasma"),
                    ["pkexec", "/usr/bin/pocknix-layer", "remove", "desktop-plasma"], true, () => refresh()));
            return;
        }
        window.confirm(i18n("Install desktop Plasma (preview)?"),
            i18n("The regular KDE desktop with a taskbar, as a second choice next to Plasma Mobile. It is a preview until the next Pocknix release puts all of Plasma on one version.\n\nThis runs a full system update first."),
            i18n("Install"), () => window.runTask(i18n("Installing desktop Plasma"),
                ["pkexec", "/usr/bin/pocknix-layer", "install", "desktop-plasma"], true, (code) => {
                    refresh();
                    if (code !== 0) {
                        return;
                    }
                    // Outside a desktop session there is nothing to log out of: just make it the pick.
                    if (!Shell.env("DESKTOP_SESSION")) {
                        Shell.run(["pocknix-desktop-select", "plasma"], () => refresh());
                        window.message(i18n("Desktop Plasma is installed"), i18n("Desktop mode starts it from now on."));
                        return;
                    }
                    window.confirm(i18n("Desktop Plasma is installed"),
                        i18n("Switch to it now? This logs out of the current desktop, so open apps close: save your work first."),
                        i18n("Switch"), () => Shell.run(["pocknix-desktop-select", "plasma", "--now"]));
                }));
    }

    // --- system -------------------------------------------------------------------------------

    function switchMode() {
        if (mode === "locked") {
            window.confirm(i18n("Switch to rolling mode?"),
                i18n("Rolling mode is NOT recommended. It switches this device from the tested Pocknix package base to live Arch Linux ARM. Any upstream update can then break the Steam session, graphics, or boot until the next Pocknix release.\n\nIt exists for people who want to manage packages with pacman themselves, and it is unsupported. The next page asks you to type ROLL."),
                i18n("Continue"), () => window.runTask(i18n("Switching to rolling mode"),
                    ["pkexec", "/usr/bin/pocknix-base", "rolling"], true, () => refresh()));
        } else if (mode === "rolling") {
            window.confirm(i18n("Return to locked mode?"),
                i18n("Every base package converges back to the Pocknix snapshot (downgrades included). Software installed while rolling may block this; the output names it if so."),
                i18n("Continue"), () => window.runTask(i18n("Returning to locked mode"),
                    ["pkexec", "/usr/bin/pocknix-base", "locked"], true, () => refresh()));
        }
    }

    // The CLI keeps its own typed FLASH/REPAIR confirmation.
    function updateBootloader() {
        const ver = abl.shipped_version || "";
        const text = abl.state === "gptrepair"
            ? i18n("This device's partition table is damaged and must be repaired before the bootloader can be installed. Many Retroid units ship this way. Only a single 4 KB header is rewritten, from this disk's own backup copy; no partition contents are touched and the original is kept.\n\nAfterwards the bootloader (ABL) %1 is installed, which rewrites both bootloader slots.\n\nKeep the device plugged in. You confirm each step on the next page.", ver)
            : i18n("Replace the device bootloader (ABL) with the ROCKNIX %1 build Pocknix ships? This rewrites both bootloader slots on internal storage. If it is interrupted the device will not boot and needs a PC to recover.\n\nKeep it plugged in. The current bootloader is backed up to the boot partition first, and each slot is verified after writing. The next page asks you to type FLASH.", ver);
        window.confirm(i18n("Update the bootloader?"), text, i18n("Continue"),
            () => window.runTask(i18n("Bootloader"), ["pkexec", "/usr/bin/pocknix-update-abl"], true, () => {
                refresh();
                refreshAbl();
            }));
    }

    FormCard.FormHeader {
        title: i18n("Remote access and sharing")
    }

    FormCard.FormCard {
        FormCard.FormSwitchDelegate {
            text: i18n("Remote access (SSH)")
            enabled: section.busy === 0
            checked: section.sshOn
            onToggled: {
                checked = Qt.binding(() => section.sshOn);
                section.toggleSsh();
            }
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormSwitchDelegate {
            text: i18n("File sharing (SMB)")
            enabled: section.busy === 0
            description: section.shareInstalled ? "" : i18n("Installs Samba first")
            checked: section.shareOn
            onToggled: {
                checked = Qt.binding(() => section.shareOn);
                section.toggleShare();
            }
        }
    }

    FormCard.FormHeader {
        title: i18n("Updates and snapshots")
    }

    FormCard.FormCard {
        FormCard.FormButtonDelegate {
            text: i18n("System status")
            icon.name: "dialog-information"
            onClicked: window.openPage("pocknix/StatusPage.qml")
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormButtonDelegate {
            text: i18n("Roll back the last update")
            icon.name: "edit-undo"
            onClicked: window.openPage("pocknix/RollbackPage.qml", {internal: false})
        }
        FormCard.FormDelegateSeparator {
            visible: section.internalCandidate
        }
        FormCard.FormButtonDelegate {
            visible: section.internalCandidate
            text: i18n("Roll back the internal install")
            icon.name: "edit-undo"
            onClicked: window.openPage("pocknix/RollbackPage.qml", {internal: true})
        }
        FormCard.FormDelegateSeparator {
            visible: section.mode === "locked" || section.mode === "rolling"
        }
        FormCard.FormButtonDelegate {
            visible: section.mode === "locked" || section.mode === "rolling"
            text: section.mode === "locked" ? i18n("Switch to rolling mode") : i18n("Return to locked mode")
            description: section.mode === "locked" ? i18n("Locked (recommended)") : i18n("Rolling (unsupported)")
            icon.name: "system-software-update"
            onClicked: section.switchMode()
        }
    }

    FormCard.FormHeader {
        title: i18n("Emulation")
    }

    FormCard.FormCard {
        FormCard.FormButtonDelegate {
            text: section.layerInstalled ? i18n("Remove the emulation layer") : i18n("Install the emulation layer")
            description: i18n("ES-DE and the emulators")
            icon.name: "input-gaming"
            onClicked: section.toggleLayer()
        }
        FormCard.FormDelegateSeparator {
            visible: section.emulators.length > 0
        }
        FormCard.FormButtonDelegate {
            visible: section.emulators.length > 0
            text: i18n("Restore emulator default settings")
            icon.name: "edit-reset"
            onClicked: window.openPage("pocknix/DefaultsPage.qml", {emulators: section.emulators})
        }
    }

    FormCard.FormHeader {
        title: i18n("Desktop")
        visible: section.desktops.length > 0
    }

    FormCard.FormCard {
        visible: section.desktops.length > 0

        FormCard.FormButtonDelegate {
            visible: section.desktops.length >= 2
            text: i18n("Desktop mode starts")
            description: (section.desktops.find(d => d.active) || {label: ""}).label
            icon.name: "preferences-desktop"
            onClicked: window.openPage("pocknix/DesktopPage.qml", {desktops: section.desktops})
        }
        FormCard.FormDelegateSeparator {
            visible: section.desktops.length >= 2
        }
        FormCard.FormButtonDelegate {
            text: section.plasmaInstalled ? i18n("Remove desktop Plasma") : i18n("Install desktop Plasma (preview)")
            icon.name: "plasma"
            onClicked: section.togglePlasma()
        }
    }

    FormCard.FormHeader {
        title: i18n("Storage and boot")
    }

    FormCard.FormCard {
        FormCard.FormButtonDelegate {
            text: i18n("Install or remove internal Pocknix")
            icon.name: "drive-harddisk"
            onClicked: Shell.launch(["/usr/bin/pocknix-installer-gui"])
        }
        FormCard.FormDelegateSeparator {
            visible: ["differs", "mixed", "gptrepair", "uptodate"].includes(section.abl.state)
        }
        FormCard.FormButtonDelegate {
            visible: ["differs", "mixed", "gptrepair", "uptodate"].includes(section.abl.state)
            enabled: section.abl.state !== "uptodate"
            text: section.abl.state === "uptodate" ? i18n("Bootloader is up to date")
                : section.abl.state === "gptrepair" ? i18n("Repair the partition table and install the bootloader")
                : i18n("Install or update the bootloader")
            description: section.abl.shipped_version || ""
            icon.name: "system-reboot"
            onClicked: section.updateBootloader()
        }
    }
}
