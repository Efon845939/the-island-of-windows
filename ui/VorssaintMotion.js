// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint
// Modified for the Efon Linux port: Swift NotchMotion/NotchMotionTimeline translated to JavaScript.
// Upstream a5da7633e09d0ebbf5b5607c0434ded28a239469, NotchSupport.swift:2860-3130.
.pragma library

function spring(from, to, width) {
    // Softer than upstream (0.44 / 0.38 / 0.30 / 0.26, bounce 0.25 / 0.22): less overshoot, a longer settle.
    let duration = to > from ? (width ? 0.52 : 0.48) : (width ? 0.38 : 0.34);
    let bounce = to > from ? (width ? 0.12 : 0.10) : 0;
    const travel = Math.abs(to - from);
    if (bounce > 0 && travel > 0) {
        const damping = 1 - bounce;
        const overshoot = Math.exp(-Math.PI * damping / Math.sqrt(1 - damping * damping));
        if (travel * overshoot > 12) {
            const share = Math.log(12 / travel);
            bounce = 1 + share / Math.sqrt(Math.PI * Math.PI + share * share);
        }
    }
    return { duration: duration, bounce: bounce };
}
function progress(time, params) {
    if (time <= 0) return 0;
    const natural = 2 * Math.PI / params.duration;
    const damping = 1 - params.bounce;
    if (damping >= 1) return 1 - Math.exp(-natural * time) * (1 + natural * time);
    const damped = natural * Math.sqrt(1 - damping * damping);
    return 1 - Math.exp(-damping * natural * time)
        * (Math.cos(damped * time) + damping * natural / damped * Math.sin(damped * time));
}
function value(legs, time, width) {
    if (!legs.length) return 0;
    let result = legs[0].from;
    for (const leg of legs) {
        if (leg.from !== leg.to) result += (leg.to - leg.from) * progress(time - leg.begin, spring(leg.from, leg.to, width));
    }
    return Math.max(0, Math.min(result, Math.max(legs[0].from, legs[legs.length - 1].to) + 12));
}
function continued(legs, end, time) {
    if (!legs.length) return null;
    const last = legs[legs.length - 1];
    if (end === last.to) return legs;
    const firstMoving = legs.find(function(leg) { return leg.from !== leg.to; });
    const heading = firstMoving ? firstMoving.to - firstMoving.from : 0;
    if (heading !== 0 && (end > last.to) !== (heading > 0)) return null;
    return legs.concat([{ begin: time, from: last.to, to: end }]);
}
function settlingTime(widthLegs, heightLegs, begin) {
    const targetW = widthLegs[widthLegs.length - 1].to;
    const targetH = heightLegs[heightLegs.length - 1].to;
    const step = 1 / 240;
    let settled = step;
    for (let t = step; t < 2; t += step) {
        if (Math.abs(value(widthLegs, begin + t, true) - targetW) > 0.5
            || Math.abs(value(heightLegs, begin + t, false) - targetH) > 0.5) settled = t + step;
    }
    return settled;
}
// NotchGlassFade: glass opens only over the last 48 points of vertical travel.
function glassOpenness(height, targetHeight) {
    const range = Math.min(48, Math.max(1, targetHeight - 34));
    return Math.max(0, Math.min(1, (height - (targetHeight - range)) / range));
}
// start: where the glass begins, from the top (0 = the whole panel, 1 = none of it).
// Keep at least ~50% smoked-dark scrim even at the bottom edge so white text stays legible over white windows.
function glassShade(depth, openness, start) {
    if (start >= 1 || depth <= start) return 1;
    return 1 - openness * 0.50 * Math.pow((depth - start) / (1 - start), 1.45);
}
