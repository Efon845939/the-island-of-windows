.pragma library

var STEPS = [
    {
        id: "profile",
        title: "Set power profile to Power Saver",
        hint: "Switches CPU EPP and ACPI platform profile to power-saver.",
        icon: "leaf"
    },
    {
        id: "refreshRate",
        title: "Lower display refresh rate to 60 Hz",
        hint: "Drops internal panel refresh rate while low-power mode is active.",
        icon: "preferences-desktop-display"
    },
    {
        id: "screenBrightness",
        title: "Cap screen brightness",
        hint: "Keeps panel brightness below the configured target threshold.",
        icon: "sun"
    },
    {
        id: "keyboardBrightness",
        title: "Turn off keyboard backlight",
        hint: "Sets keyboard backlight to 0% and restores it when leaving low-power mode.",
        icon: "keyboard-brightness"
    },
    {
        id: "fanCurve",
        title: "Switch fans to Quiet curve",
        hint: "Sets ASUS fan profile to lowest noise and power draw.",
        icon: "balanced"
    },
    {
        id: "cpuTdp",
        title: "Lower CPU power limits",
        hint: "Sets platform PL1/PL2/PL3 TDP caps to baseline wattage.",
        icon: "performance"
    },
    {
        id: "panelOverdrive",
        title: "Disable panel overdrive",
        hint: "Turns off panel response-time overdrive to save display power.",
        icon: "battery"
    },
    {
        id: "visualEffects",
        title: "Disable island glass blur & animations",
        hint: "Reduces compositor and GPU shader overhead on battery.",
        icon: "configure"
    },
    {
        id: "bluetooth",
        title: "Turn off Bluetooth when idle",
        hint: "Disables Bluetooth radio only when no devices are connected.",
        icon: "bluetooth"
    }
];

function parseSteps(rawJson) {
    var out = {};
    for (var i = 0; i < STEPS.length; i++) {
        out[STEPS[i].id] = true;
    }
    if (!rawJson || typeof rawJson !== "string") return out;
    try {
        var parsed = JSON.parse(rawJson);
        if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
            for (var j = 0; j < STEPS.length; j++) {
                var sid = STEPS[j].id;
                if (parsed[sid] === false) out[sid] = false;
                else if (parsed[sid] === true) out[sid] = true;
            }
        }
    } catch (e) {}
    return out;
}

function isStepEnabled(rawJson, stepId) {
    return parseSteps(rawJson)[stepId] !== false;
}

function enabledCount(rawJson) {
    var map = parseSteps(rawJson);
    var count = 0;
    for (var i = 0; i < STEPS.length; i++) {
        if (map[STEPS[i].id] !== false) count++;
    }
    return count;
}

function setStepJson(rawJson, stepId, enabled) {
    var map = parseSteps(rawJson);
    map[stepId] = !!enabled;
    return JSON.stringify(map);
}

function allEnabledJson() {
    var map = {};
    for (var i = 0; i < STEPS.length; i++) {
        map[STEPS[i].id] = true;
    }
    return JSON.stringify(map);
}
