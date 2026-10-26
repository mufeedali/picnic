// Reports the focused window (and its fullscreen changes) to picnic-padkeys.
let watched = null;

function report() {
    const w = workspace.activeWindow;
    callDBus("org.picnic.PadKeys", "/org/picnic/PadKeys", "org.picnic.PadKeys", "WindowActivated",
             w ? String(w.resourceClass) : "", w ? String(w.resourceName) : "",
             w ? w.fullScreen : false);
}

workspace.windowActivated.connect(function (w) {
    if (watched) {
        watched.fullScreenChanged.disconnect(report);
    }
    watched = w;
    if (w) {
        w.fullScreenChanged.connect(report);
    }
    report();
});
report();
