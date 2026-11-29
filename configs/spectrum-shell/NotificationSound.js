.pragma library

function eventFor(notification, muted) {
    const hints = notification.hints || {};
    if (muted || hints["suppress-sound"] === true || hints["suppress-sound"] === 1)
        return "";
    if (notification.appName === "SpectrumOS" && hints["x-spectrum-sound"] === "timer")
        return "timer";
    if (hints["sound-file"] || hints["sound-name"] || hints["value"] !== undefined)
        return "";
    const identity = [notification.appName, notification.desktopEntry, hints["desktop-entry"]]
        .map(value => String(value || "").toLowerCase()).join(" ");
    if (/telegram|whatsapp|whatsie|discord|vesktop|signal|slack|questline|spectrum volume/.test(identity))
        return "";
    return "notification";
}
