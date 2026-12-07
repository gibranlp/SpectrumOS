.pragma library

const featureRoles = {
    "accent_alt": "accent_alt", media: "accent_alt", audio: "accent_alt",
    audioRecorder: "accent_alt", mouse: "accent_alt", typography: "accent_alt",
    calculator: "accent_alt", clipboard: "accent_alt", color: "accent_alt", "default-apps": "accent_alt",
    "success": "success", network: "success", wifi: "success", battery: "success",
    "battery-level": "success", services: "success", spectrumdrop: "success",
    updates: "success", vpn: "success",
    "warning": "warning", weather: "warning", brightness: "warning", night: "warning",
    "night-color": "warning", nightcolor: "warning", favorites: "warning", time: "warning",
    focus: "warning", breaks: "warning", "keep-awake": "warning", timer: "warning",
    rose: "rose", notifications: "rose", wallpapers: "rose", screenshot: "rose",
    recorder: "rose", webapps: "rose", appstore: "rose", igor: "rose",
    bluetooth: "accent", displays: "accent", shortcuts: "accent", hotkey: "accent", password: "accent",
    session: "accent", appimages: "accent", questline: "accent", dashboard: "accent"
};

function channels(color) {
    if (typeof color !== "string" || !/^#[0-9a-f]{6}$/i.test(color))
        return null;
    return [1, 3, 5].map(offset => parseInt(color.slice(offset, offset + 2), 16));
}

function hex(rgb) {
    return "#" + rgb.map(value => Math.round(value).toString(16).padStart(2, "0")).join("");
}

function mix(source, target, fraction) {
    return source.map((value, index) => value + (target[index] - value) * fraction);
}

function luminance(rgb) {
    const linear = rgb.map(value => {
        const channel = value / 255;
        return channel <= 0.04045 ? channel / 12.92 : Math.pow((channel + 0.055) / 1.055, 2.4);
    });
    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2];
}

function minimumContrast(rgb, backgrounds) {
    const light = luminance(rgb);
    return Math.min(...backgrounds.map(background =>
        (Math.max(light, background) + 0.05) / (Math.min(light, background) + 0.05)));
}

function readable(rgb, backgrounds) {
    if (minimumContrast(rgb, backgrounds) >= 4.5)
        return hex(rgb);
    const dark = [0, 0, 0];
    const light = [255, 255, 255];
    const target = minimumContrast(light, backgrounds) > minimumContrast(dark, backgrounds) ? light : dark;
    for (let step = 1; step < 32; ++step) {
        const candidate = mix(rgb, target, step / 32).map(Math.round);
        if (minimumContrast(candidate, backgrounds) >= 4.5)
            return hex(candidate);
    }
    return hex(target);
}

function surfaceLuminances(roles) {
    return ["background", "surface", "surface_alt"].map(key => channels(roles[key]))
        .filter(rgb => rgb !== null).map(luminance);
}

function withFeatureAccents(roles) {
    const base = channels(roles.accent);
    if (!base)
        return roles;
    const backgrounds = surfaceLuminances(roles);
    if (!backgrounds.length)
        return roles;
    const alternate = channels(roles.accent_alt) || base;
    // Los tonos de estado pueden ser fijos en la paleta; mézclalos con los del fondo para los acentos decorativos.
    const featureAccents = {
        accent: readable(base, backgrounds),
        accent_alt: readable(alternate, backgrounds),
        success: readable(mix(channels(roles.success) || base, base, 0.35), backgrounds),
        warning: readable(mix(channels(roles.warning) || alternate, alternate, 0.35), backgrounds),
        rose: readable(mix(alternate, channels(roles.error) || alternate, 0.65), backgrounds)
    };
    return Object.assign({}, roles, {featureAccents});
}

function accent(colors, feature) {
    const role = featureRoles[feature] || "accent";
    return colors.featureAccents?.[role] || colors[role] || colors.accent;
}

function blendAccents(colors, first, second) {
    const base = accent(colors, first);
    const start = channels(base);
    const end = channels(accent(colors, second));
    const backgrounds = surfaceLuminances(colors);
    return start && end && backgrounds.length ? readable(mix(start, end, 0.5), backgrounds) : base;
}
