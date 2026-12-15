// SPDX-License-Identifier: GPL-3.0-or-later
.pragma library

// Shared wall-clock synchronized procedural simulation store for WeatherGlyph so panel pill,
// closing mirror face, HomeView, and WeatherView render identical clouds/rain/lightning seamlessly.
var _modes = {};

function rand(lo, hi) {
    return lo + Math.random() * (hi - lo);
}

function makeCloudPresets(mode) {
    const isStorm = (mode === "weather-storm");
    const isFew = (mode === "weather-few-clouds" || mode === "weather-few-clouds-night");
    const isFog = (mode === "weather-fog");
    const isPrecip = isStorm || /showers|snow/.test(mode);
    const yCenter = isStorm ? -2.8 : (isPrecip ? -2.2 : (isFew ? 2.4 : (isFog ? -1.4 : 0.4)));
    const presets = isFew
        ? [
            { ax: -2.2, ay: yCenter - 0.6, sc: 0.68, depth: 0.2 },
            { ax: 0.8, ay: yCenter + 0.4, sc: 0.78, depth: 0.6 },
            { ax: -0.6, ay: yCenter + 0.8, sc: 0.88, depth: 1.0 }
          ]
        : isPrecip
        ? [
            { ax: -3.2, ay: yCenter - 0.9, sc: 0.72, depth: 0.15 },
            { ax: 2.6, ay: yCenter - 0.5, sc: 0.76, depth: 0.45 },
            { ax: -1.1, ay: yCenter + 0.3, sc: 0.86, depth: 0.75 },
            { ax: 1.2, ay: yCenter + 0.6, sc: 0.92, depth: 1.0 }
          ]
        : [
            { ax: -3.4, ay: yCenter - 1.2, sc: 0.72, depth: 0.1 },
            { ax: 2.8, ay: yCenter - 0.8, sc: 0.76, depth: 0.35 },
            { ax: -1.4, ay: yCenter + 0.2, sc: 0.84, depth: 0.65 },
            { ax: 1.5, ay: yCenter + 0.7, sc: 0.90, depth: 1.0 }
          ];
    const out = [];
    for (let i = 0; i < presets.length; i++) {
        const p = presets[i];
        out.push({
            ax: p.ax,
            ay: p.ay,
            x: p.ax + rand(-0.6, 0.6),
            y: p.ay + rand(-0.3, 0.3),
            vx: (Math.random() < 0.5 ? -1 : 1) * rand(0.14, 0.34),
            vy: (Math.random() < 0.5 ? -1 : 1) * rand(0.05, 0.14),
            tx: p.ax + rand(-1.9, 1.9),
            ty: p.ay + rand(-0.6, 0.6),
            turnIn: rand(2.5, 6.0),
            scale: p.sc * rand(0.95, 1.05),
            stretchX: rand(0.96, 1.08),
            depth: p.depth
        });
    }
    out.sort((a, b) => a.depth - b.depth);
    return out;
}

function makeDrop(randomY, isStorm, clouds) {
    const c = (clouds && clouds.length > 0) ? clouds[Math.floor(Math.random() * clouds.length)] : null;
    const cLeft = c ? (12 + c.x - 6.2 * c.scale) : 5.0;
    const cRight = c ? (12 + c.x + 6.2 * c.scale) : 19.0;
    const cBottom = c ? (12 + c.y + 1.8 * c.scale) : 11.5;
    return {
        x: rand(Math.max(3.6, cLeft), Math.min(20.4, cRight)),
        y: randomY ? rand(cBottom, 21.8) : rand(cBottom - 0.8, cBottom + 0.6),
        vy: isStorm ? rand(21.0, 31.0) : rand(14.0, 21.0),
        vx: isStorm ? rand(-4.8, -2.2) : rand(-1.6, -0.5),
        len: isStorm ? rand(2.9, 4.5) : rand(2.5, 3.9),
        alpha: rand(0.56, 0.94),
        width: isStorm ? rand(0.95, 1.35) : rand(0.98, 1.40)
    };
}

function makeFlake(randomY, clouds) {
    const c = (clouds && clouds.length > 0) ? clouds[Math.floor(Math.random() * clouds.length)] : null;
    const cLeft = c ? (12 + c.x - 6.5 * c.scale) : 4.0;
    const cRight = c ? (12 + c.x + 6.5 * c.scale) : 20.0;
    const cBottom = c ? (12 + c.y + 1.6 * c.scale) : 11.0;
    return {
        x: rand(Math.max(3.0, cLeft), Math.min(21.0, cRight)),
        y: randomY ? rand(cBottom, 22.0) : rand(cBottom - 0.6, cBottom + 0.5),
        vy: rand(4.2, 8.2),
        vxWind: rand(-1.2, 1.4),
        swayAmp: rand(0.7, 1.8),
        swayFreq: rand(1.3, 2.6),
        swayPhase: rand(0, Math.PI * 2),
        radius: rand(0.55, 1.05),
        alpha: rand(0.52, 0.92)
    };
}

function makeBolt(clouds) {
    const c = (clouds && clouds.length > 0)
        ? clouds[Math.max(0, clouds.length - 1 - Math.floor(Math.random() * Math.min(2, clouds.length)))]
        : null;
    const cxCloud = c ? (12.0 + c.x) : 12.0;
    const cyBelly = c ? (12.0 + c.y + 1.4 * c.scale) : 9.8;
    const sx = Math.max(6.8, Math.min(17.2, cxCloud + rand(-2.8, 2.8)));
    const sy = Math.max(8.8, Math.min(11.3, cyBelly));
    const swingDir = Math.random() < 0.5 ? -1 : 1;
    const ex = Math.max(3.6, Math.min(20.4, sx + swingDir * rand(-1.5, 4.4)));
    const ey = rand(21.6, 22.8);

    const segs = 5;
    const pts = [{ x: sx, y: sy }];
    for (let i = 1; i < segs; i++) {
        const frac = i / segs;
        const elbow = ((i % 2 === 1) ? 1 : -1) * swingDir * rand(1.45, 2.65);
        const px = Math.max(2.8, Math.min(21.2, sx + (ex - sx) * frac + elbow));
        const py = sy + (ey - sy) * frac + rand(-0.22, 0.22);
        pts.push({ x: px, y: py });
    }
    pts.push({ x: ex, y: ey });

    let branch = null;
    if (Math.random() < 0.90) {
        const bIdx = 1 + Math.floor(Math.random() * 2);
        const rootPt = pts[bIdx];
        const side = (rootPt.x >= (pts[bIdx + 1] ? pts[bIdx + 1].x : rootPt.x)) ? 1 : -1;
        const p1 = {
            x: Math.max(2.4, Math.min(21.6, rootPt.x + side * rand(1.5, 2.5))),
            y: rootPt.y + rand(1.6, 2.5)
        };
        const p2 = {
            x: Math.max(2.0, Math.min(22.0, p1.x + side * rand(1.1, 2.1))),
            y: Math.min(22.5, p1.y + rand(1.4, 2.4))
        };
        branch = [rootPt, p1, p2];
    }

    return {
        pts: pts,
        branch: branch,
        originX: sx,
        originY: sy,
        age: 0.0,
        life: rand(0.32, 0.50),
        doublePulse: Math.random() < 0.72
    };
}

function initMode(n) {
    const isStorm = (n === "weather-storm");
    const isClear = (n === "weather-clear" || n === "weather-clear-night");
    const clouds = isClear ? [] : makeCloudPresets(n);

    const drops = [];
    const dropCount = isStorm ? 14 : (n === "weather-showers" ? 13 : (n === "weather-showers-scattered" ? 8 : 0));
    for (let i = 0; i < dropCount; i++) drops.push(makeDrop(true, isStorm, clouds));

    const flakes = [];
    if (n === "weather-snow") {
        for (let i = 0; i < 10; i++) flakes.push(makeFlake(true, clouds));
    }

    const stars = [];
    for (let i = 0; i < 4; i++) {
        stars.push({
            x: [17.8, 6.0, 18.6, 5.4][i],
            y: [5.4, 6.8, 17.5, 16.5][i],
            speed: rand(1.4, 2.8),
            phase: rand(0, Math.PI * 2),
            maxR: [2.0, 1.5, 1.4, 1.15][i]
        });
    }

    const fogs = [];
    if (n === "weather-fog") {
        for (let i = 0; i < 3; i++) {
            fogs.push({
                x: rand(3.5, 8.5),
                y: 14.2 + i * 2.5,
                len: rand(7.0, 10.5),
                vx: (i % 2 === 0 ? 1 : -1) * rand(0.28, 0.55),
                alpha: rand(0.45, 0.78)
            });
        }
    }

    const now = Date.now();
    _modes[n] = {
        kind: n,
        clouds: clouds,
        drops: drops,
        flakes: flakes,
        stars: stars,
        fogs: fogs,
        activeBolt: null,
        boltCooldown: isStorm ? rand(0.18, 0.36) : 999,
        simClock: 0.0,
        lastMs: now
    };
    return _modes[n];
}

function _integrate(s, dt) {
    const n = s.kind;
    const isStorm = (n === "weather-storm");
    s.simClock += dt;

    for (let i = 0; i < s.clouds.length; i++) {
        const c = s.clouds[i];
        c.turnIn -= dt;
        if (c.turnIn <= 0) {
            c.tx = c.ax + rand(-2.0, 2.0);
            c.ty = c.ay + rand(-0.6, 0.6);
            c.turnIn = rand(3.2, 7.0);
        }
        const dxT = c.tx - c.x;
        const dyT = c.ty - c.y;
        const dist = Math.sqrt(dxT * dxT + dyT * dyT) || 1.0;
        const targetVx = (dxT / dist) * 0.28;
        const targetVy = (dyT / dist) * 0.10;
        c.vx += (targetVx - c.vx) * Math.min(1.0, dt * 1.4);
        c.vy += (targetVy - c.vy) * Math.min(1.0, dt * 1.4);
        c.x += c.vx * dt;
        c.y += c.vy * dt;
    }

    for (let i = 0; i < s.drops.length; i++) {
        const d = s.drops[i];
        d.x += d.vx * dt;
        d.y += d.vy * dt;
        if (d.y >= 22.8) {
            s.drops[i] = makeDrop(false, isStorm, s.clouds);
        }
    }

    for (let i = 0; i < s.flakes.length; i++) {
        const f = s.flakes[i];
        f.y += f.vy * dt;
        f.x += (f.vxWind + Math.sin(s.simClock * f.swayFreq + f.swayPhase) * f.swayAmp) * dt;
        if (f.y > 23.0 || f.x < -1.0 || f.x > 25.0) {
            s.flakes[i] = makeFlake(false, s.clouds);
        }
    }

    for (let i = 0; i < s.fogs.length; i++) {
        const fg = s.fogs[i];
        fg.x += fg.vx * dt;
        if (fg.x < 1.5 || fg.x + fg.len > 22.5) fg.vx = -fg.vx;
    }

    if (isStorm) {
        if (s.activeBolt) {
            s.activeBolt.age += dt;
            if (s.activeBolt.age >= s.activeBolt.life) {
                s.activeBolt = null;
                s.boltCooldown = rand(0.85, 2.2);
            }
        } else {
            s.boltCooldown -= dt;
            if (s.boltCooldown <= 0) {
                s.activeBolt = makeBolt(s.clouds);
            }
        }
    }
}

function getAndStep(mode, animated) {
    let s = _modes[mode];
    if (!s) s = initMode(mode);
    if (!animated) return s;

    const now = Date.now();
    let elapsed = (now - s.lastMs) / 1000.0;
    // Skip duplicate step calls within 20ms from multiple simultaneous WeatherGlyph instances (mirror + pill + home).
    if (elapsed < 0.020) return s;

    s.lastMs = now;
    // Fast-forward cleanly in <=0.05s substeps when resuming after hidden state (never freezes behind).
    elapsed = Math.min(1.5, Math.max(0.0, elapsed));
    while (elapsed > 0.001) {
        const step = Math.min(0.05, elapsed);
        _integrate(s, step);
        elapsed -= step;
    }
    return s;
}
