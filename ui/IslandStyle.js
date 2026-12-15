// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Modified for the Efon Linux port: the surface ideas of PanelSurface (Theme.swift) and
// NotchControlSurface / NotchButtonStyle (NotchComponents.swift) as one token set, recoloured
// black and white (Beşiktaş theme; only danger stays red). Import as `import "IslandStyle.js" as Style`.
// Colours are "#AARRGGBB" (alpha first) where translucent.
.pragma library

// Palette
var gold = "#f4f4f4";            // accent, focus ring, "on" state: white
var green = "#ffffff";           // unread / positive
var danger = "#e0524a";          // >= 90 % meters, today's event mark
var warn = "#d9d9d9";            // volume over 100 %
var textPrimary = "#ffffff";     // titles, numbers (high contrast over liquid glass)
var textBody = "#ececf0";        // body copy
var textSecondary = "#c8c8ce";   // labels, dates (readable over bright windows)
var textTertiary = "#b0b0b8";    // captions, timestamps, clock seconds
var textDisabled = "#5c5c5c";
var ink = "#ededed";             // icon tint on a neutral tile
var inkOnAccent = "#0a0a0a";     // text on a white accent fill

// The closed pill and passive banners are one flat, fully opaque near-black body. The opened island is
// the only glass: black at the top, fading to translucent at the bottom over the KWin blur.
var surfaceSolid = "#0a0a0a";
var popover = "#161616";         // pop-up menus over the panel: opaque, so the text stays readable
// Optional olive wash and hairline edge for other GlassSurface callers (not used by the island).
var surfaceWash = "#141414";
var surfaceWashOpacity = 0.35;
var edge = "#16ffffff";
var edgeHover = "#25ffffff";

// Controls and cards: a flat, semi-transparent white over the panel (no outline, no sheen), so the glass
// and what is behind it show through. A border appears only as the keyboard focus ring.
var fill = "#05ffffff";          // ~2 % ultra-sheer glass tint
var fillHover = "#0effffff";     // ~5.5 %
var fillPress = "#16ffffff";     // ~8.6 %
var stroke = "#00000000";
var strokeHover = "#00000000";
var goldFill = "#12ffffff";
var goldFillHover = "#1affffff";
var goldStroke = "#00000000";
var greenFill = "#10ffffff";
var greenFillHover = "#18ffffff";
var greenStroke = "#00000000";
var focusWidth = 1.5;
var disabledOpacity = 0.4;       // NotchButtonStyle: disabled controls at 40 %

// Opaque tones, only where something behind must not show through (stacked notification cards).
var solidLow = "#141414";
var solidMid = "#191919";
var solidHigh = "#1f1f1f";
var solidHover = "#262626";
var solidEdge = "#22ffffff";

// Tracks for sliders and ring gauges.
var track = "#2e2e2e";
var trackSoft = "#24ffffff";
var trackFill = "#f5f5f5";

// Radii: round controls are capsules (height / 2); tiles, cards and fields share three steps.
var radiusTile = 14;     // shortcut strip, tool grid, list rows
var radiusCard = 16;     // notification cards, confirmation panel
var radiusField = 12;    // text fields, small rows, event rows
var radiusArt = 12;      // album art in the home media card
function capsule(height) { return height / 2; }

// Typography (Apple San Francisco tokens)
var fontDisplay = "SF Pro Display";
var fontText = "SF Pro Text";
var fontNumbers = "SF Pro Rounded";
var fontMono = "SF Mono";

function fontFor(size, isNumeric) {
    if (isNumeric) return fontNumbers;
    return (size >= 20) ? fontDisplay : fontText;
}

// Type: base pixel sizes before fontScale. Weights: titles DemiBold, numbers Medium/Bold.
var sizeDisplay = 46;    // home clock (reference: a big, clear clock)
var sizeSeconds = 22;    // seconds beside the home clock
var sizeSubtitle = 14;   // date under the clock
var sizeTitle = 14;
var sizeBody = 13;
var sizeLabel = 12;
var sizeCaption = 11;
var sizeMicro = 10;
function px(base, fontScale) { return Math.round(base * (fontScale || 115) / 100); }

function resolveOsdIcon(rawIcon, rawLabel, isMutedValue) {
    var ic = String(rawIcon || "").toLowerCase();
    var lb = String(rawLabel || "").toLowerCase();
    if (ic.indexOf("warning") >= 0 || ic.indexOf("error") >= 0 || ic.indexOf("dialog-") >= 0) return "warning";
    if (ic.indexOf("keyboard-brightness") >= 0 || ((ic.indexOf("keyboard") >= 0 || ic.indexOf("kbd") >= 0) && ic.indexOf("brightness") >= 0) || (lb.indexOf("klavye") >= 0 && lb.indexOf("parlakl") >= 0)) return "keyboard-brightness";
    if (ic.indexOf("brightness") >= 0 || lb.indexOf("parlakl") >= 0) return "sun";
    if (ic.indexOf("camera-off") >= 0 || ic.indexOf("video-off") >= 0 || lb.indexOf("kamera kapat") >= 0
        || lb.indexOf("kamera kapalı") >= 0 || lb.indexOf("kamera bulunamad") >= 0 || lb.indexOf("kamera yok") >= 0 || lb.indexOf("kapatma yok") >= 0) return "video-off";
    if (ic === "video" || ic.indexOf("camera") >= 0 || lb.indexOf("kamera") >= 0) return "video";
    if (ic.indexOf("touchpad-off") >= 0 || (ic.indexOf("touchpad") >= 0 && lb.indexOf("kapal") >= 0)) return "touchpad-off";
    if (ic.indexOf("touchpad") >= 0) return "touchpad";
    if (ic.indexOf("virtual") >= 0 && ic.indexOf("off") >= 0) return "keyboard-off";
    if (ic.indexOf("keyboard-layout") >= 0 || ic.indexOf("keyboard-virtual") >= 0) return "keyboard";
    if (ic.indexOf("caps-lock") >= 0 || ic.indexOf("num-lock") >= 0 || lb.indexOf("caps lock") >= 0 || lb.indexOf("num lock") >= 0) return "lock";
    // Check power/fan profiles before mute ("Fan · Sessiz") and generic "fan" checks.
    if (lb.indexOf("performans") >= 0 || lb.indexOf("performance") >= 0 || lb.indexOf("turbo") >= 0 || ic.indexOf("performance") >= 0) return "performance";
    if (lb.indexOf("dengeli") >= 0 || lb.indexOf("balanced") >= 0 || ic.indexOf("balanced") >= 0) return "balanced";
    if (lb.indexOf("tasarruf") >= 0 || lb.indexOf("düşük güç") >= 0 || lb.indexOf("dusuk guc") >= 0
        || lb.indexOf("quiet") >= 0 || lb.indexOf("silent") >= 0 || lb.indexOf("low-power") >= 0 || lb.indexOf("low power") >= 0
        || lb.indexOf("power-saver") >= 0 || lb.indexOf("power saver") >= 0
        || ic.indexOf("power-saver") >= 0 || ic.indexOf("powersave") >= 0 || ic.indexOf("low-power") >= 0
        || ((ic === "speedometer" || ic.indexOf("power") >= 0 || ic.indexOf("fan") >= 0 || lb.indexOf("fan") >= 0 || lb.indexOf("profil") >= 0) && lb.indexOf("sessiz") >= 0)) {
        return "leaf";
    }
    if (ic.indexOf("microphone") >= 0 || lb.indexOf("mikrofon") >= 0) {
        return (ic.indexOf("muted") >= 0 || ic.indexOf("off") >= 0 || lb.indexOf("sessiz") >= 0 || lb.indexOf("kapal") >= 0 || isMutedValue) ? "mic-off" : "mic";
    }
    if (ic.indexOf("muted") >= 0 || lb.indexOf("sessiz") >= 0 || isMutedValue) return "mute";
    if (ic.indexOf("headphone") >= 0 || ic.indexOf("headset") >= 0 || ic.indexOf("handsfree") >= 0) return "headphones";
    if (ic.indexOf("bluetooth") >= 0) return (ic.indexOf("inactive") >= 0 || ic.indexOf("off") >= 0 || lb.indexOf("kapal") >= 0) ? "bluetooth-off" : "bluetooth";
    if (ic.indexOf("wifi") >= 0 || ic.indexOf("network-wireless") >= 0) return (ic.indexOf("off") >= 0 || ic.indexOf("disabled") >= 0 || lb.indexOf("kapal") >= 0) ? "wifi-off" : "wifi";
    if (ic.indexOf("mobile") >= 0 || ic.indexOf("wwan") >= 0) return "network";
    if (lb.indexOf("aura") === 0) return "sparkles";
    if (ic.indexOf("fan") >= 0 || lb.indexOf("fan") >= 0 || ic === "speedometer") return "fan";
    if (ic.indexOf("caffeine") >= 0 || ic.indexOf("battery") >= 0 || ic.indexOf("power") >= 0 || lb.indexOf("pil") >= 0) return "leaf";
    if (ic.indexOf("desktop") >= 0) return "grid";
    return "volume";
}

function isProfileOsdIcon(mappedIcon) {
    return mappedIcon === "performance" || mappedIcon === "balanced" || mappedIcon === "leaf" || mappedIcon === "fan";
}

function isIconOnlyOsd(mappedIcon, rawIcon, hasProgress) {
    if (hasProgress) return false;
    var ic = String(rawIcon || "").toLowerCase();
    return mappedIcon === "mute" || mappedIcon === "mic" || mappedIcon === "mic-off"
        || mappedIcon === "touchpad" || mappedIcon === "touchpad-off"
        || mappedIcon === "wifi" || mappedIcon === "wifi-off"
        || mappedIcon === "bluetooth" || mappedIcon === "bluetooth-off"
        || mappedIcon === "video" || mappedIcon === "video-off"
        || mappedIcon === "headphones" || ic.indexOf("caffeine") >= 0
        || isProfileOsdIcon(mappedIcon);
}
