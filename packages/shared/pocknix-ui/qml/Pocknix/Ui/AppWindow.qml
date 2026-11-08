import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import Pocknix.Ui

// The children are the tab pages (TabPage).
QQC2.ApplicationWindow {
    id: root
    default property alias pages: stack.data
    property alias currentIndex: rail.currentIndex

    visible: true
    visibility: Host.gamescope ? Window.FullScreen : Window.AutomaticVisibility
    width: Theme.unit * 44
    height: Theme.unit * 26
    color: Theme.background

    palette {
        window: Theme.background
        windowText: Theme.text
        base: Theme.surface
        alternateBase: Theme.surfaceHigh
        text: Theme.text
        button: Theme.surfaceHigh
        buttonText: Theme.text
        highlight: Theme.accentFill
        highlightedText: Theme.accentText
        placeholderText: Theme.textMuted
        mid: Theme.border
        // Basic fills switches, progress bars and busy indicators with `dark`.
        dark: Theme.accent
        light: Theme.surfaceHigh
        midlight: Theme.surfaceHigh
        shadow: "#000000"
        toolTipBase: Theme.surfaceHigh
        toolTipText: Theme.text
    }

    // { title, text, confirmText, hold, danger, yes }: yes() runs on confirm.
    function ask(o) {
        askSheet.title = o.title
        askSheet.text = o.text || ""
        askSheet.confirmText = o.confirmText || qsTr("OK")
        askSheet.cancelText = o.notice ? "" : qsTr("Cancel")
        askSheet.hold = !!o.hold
        askSheet.danger = !!o.danger
        askSheet.yes = o.yes || null
        askSheet.open()
    }
    function notice(title, text) {
        ask({ title: title, text: text, notice: true })
    }
    // A success with nothing to act on; anything to read or act on goes in notice().
    function toast(title, text) {
        toaster.show(title, text)
    }

    // Only the TabPage children are pages: a Repeater making them sits among them.
    readonly property var tabPages: Array.from(stack.children).filter(c => c instanceof TabPage && c.available)

    // Picnic: the controller hooks pocknix-ui-host calls. A shoulder button changes tab and
    // hands focus to the new page's first control.
    function stepPage(step) {
        const i = rail.currentIndex + step
        if (i < 0 || i >= tabPages.length)
            return
        rail.currentIndex = i
        const page = tabPages[i]
        const first = page.nextItemInFocusChain(true)
        if (first && isInside(first, page))
            first.forceActiveFocus(Qt.TabFocusReason)
        else
            page.forceActiveFocus()
        ensureFocusVisible()
    }
    // A Tab move can land below the fold of a page: scroll it into view.
    function ensureFocusVisible() {
        const item = activeFocusItem
        const page = tabPages[rail.currentIndex]
        if (!item || !page || !isInside(item, page))
            return
        const top = item.mapToItem(page.contentItem, 0, 0).y - Theme.spacing
        const bottom = top + item.height + Theme.spacing * 2
        if (top < page.contentY)
            page.contentY = Math.max(0, top)
        else if (bottom > page.contentY + page.height)
            page.contentY = Math.min(page.contentHeight - page.height, bottom - page.height)
    }
    function isInside(item, ancestor) {
        for (let p = item; p; p = p.parent) {
            if (p === ancestor)
                return true
        }
        return false
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        NavRail {
            id: rail
            Layout.fillHeight: true
            visible: root.tabPages.length > 1
            pages: root.tabPages.map(p => ({ title: p.title, icon: p.icon }))
        }

        StackLayout {
            id: stack
            Layout.fillWidth: true
            Layout.fillHeight: true
            // Picnic: rail positions skip unavailable pages, the stack's do not.
            currentIndex: Math.max(0, Array.from(children).indexOf(root.tabPages[rail.currentIndex]))
            // Monochrome theme icons take Kirigami's text colour.
            Kirigami.Theme.inherit: false
            Kirigami.Theme.textColor: Theme.text
            Kirigami.Theme.backgroundColor: Theme.background
            Kirigami.Theme.highlightColor: Theme.accent
        }
    }

    ConfirmSheet {
        id: askSheet
        property var yes: null
        onAccepted: {
            const f = yes
            yes = null
            if (f)
                f()
        }
    }

    Toast {
        id: toaster
        // centred on the pages, not the whole window
        x: (rail.visible ? rail.width : 0) + (root.width - (rail.visible ? rail.width : 0) - width) / 2
    }
}
