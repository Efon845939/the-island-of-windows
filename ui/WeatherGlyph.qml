// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "WeatherSim.js" as WeatherSim

Item {
    id: glyph
    property string iconName: "weather-clouds"
    property bool dimmedNight: false
    property real subtleOpacity: 1.0
    property real strokeWidth: 1.55
    property bool animated: true

    readonly property string normalized: String(iconName || "weather-clouds").replace(/-symbolic$/, "")
    readonly property bool timerRunning: stepTimer.running

    Component.onCompleted: {
        WeatherSim.getAndStep(normalized, false);
        canvas.requestPaint();
    }
    onNormalizedChanged: {
        WeatherSim.getAndStep(normalized, false);
        canvas.requestPaint();
    }
    onVisibleChanged: if (visible) canvas.requestPaint()
    onAnimatedChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()

    Timer {
        id: stepTimer
        interval: /showers|storm|snow/.test(glyph.normalized) ? 34 : 72
        repeat: true
        running: glyph.visible && glyph.animated && glyph.normalized !== "weather-clear"
        onTriggered: {
            WeatherSim.getAndStep(glyph.normalized, true);
            canvas.requestPaint();
        }
    }

    opacity: Math.max(0, Math.min(1, subtleOpacity * (dimmedNight ? 0.92 : 1.0)))

    Canvas {
        id: canvas
        objectName: "weatherGlyphCanvas"
        anchors.fill: parent
        antialiasing: true
        renderStrategy: Canvas.Cooperative

        onPaint: {
            const sim = WeatherSim.getAndStep(glyph.normalized, glyph.animated && glyph.visible);
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            if (w <= 1 || h <= 1 || !sim) return;
            ctx.clearRect(0, 0, w, h);

            const n = glyph.normalized;
            const sec = glyph.animated ? sim.simClock : 1.25;
            const tau = Math.PI * 2;
            const s = Math.min(w, h) / 24.0;
            const ox = (w - 24 * s) * 0.5;
            const oy = (h - 24 * s) * 0.5;
            const sw = Math.max(1.0, glyph.strokeWidth);

            const sunInk = "#ffd43b";
            const moonInk = "#efd07a";
            const rainInk = "#6aaefb";
            const rainTip = "rgba(186, 230, 253, 0.30)";
            const snowInk = "#e4f4ff";
            const fogInk = "#b0bac9";

            ctx.save();
            ctx.translate(ox, oy);
            ctx.scale(s, s);
            ctx.beginPath();
            ctx.rect(0, 0, 24, 24);
            ctx.clip();
            ctx.lineCap = "round";
            ctx.lineJoin = "round";

            function drawSolidCloud(c, isStorm, flashStrength, boltOriginX) {
                ctx.save();
                ctx.translate(12 + c.x, 12 + c.y);
                ctx.scale(c.scale * (c.stretchX || 1.0), c.scale);
                ctx.translate(-12, -13);

                ctx.beginPath();
                ctx.moveTo(6.7, 15.2);
                ctx.lineTo(16.9, 15.2);
                ctx.bezierCurveTo(19.0, 15.2, 20.6, 13.6, 20.6, 11.6);
                ctx.bezierCurveTo(20.6, 9.75, 19.2, 8.25, 17.35, 8.05);
                ctx.bezierCurveTo(16.65, 5.45, 14.3, 3.6, 11.5, 3.6);
                ctx.bezierCurveTo(8.35, 3.6, 5.85, 6.0, 5.65, 9.1);
                ctx.bezierCurveTo(3.85, 9.45, 2.7, 11.0, 2.95, 12.8);
                ctx.bezierCurveTo(3.15, 14.2, 4.75, 15.2, 6.7, 15.2);
                ctx.closePath();

                const d = c.depth;
                const grad = ctx.createLinearGradient(0, 3.6, 0, 15.6);
                if (isStorm) {
                    const lit = flashStrength > 0.05 ? Math.max(0.15, 1.0 - Math.abs((12 + c.x) - boltOriginX) / 9.0) * flashStrength : 0;
                    const topC = d > 0.65 ? (lit > 0.2 ? "#cbd5e1" : "#94a3b8") : (lit > 0.2 ? "#94a3b8" : "#64748b");
                    const botC = d > 0.65 ? (lit > 0.2 ? "#fef08a" : "#475569") : "#334155";
                    grad.addColorStop(0, topC);
                    grad.addColorStop(1, botC);
                    ctx.fillStyle = grad;
                    ctx.fill();
                    ctx.strokeStyle = d > 0.7 ? "rgba(226, 232, 240, 0.55)" : "rgba(148, 163, 184, 0.28)";
                } else {
                    if (d > 0.7) {
                        grad.addColorStop(0, "#ffffff");
                        grad.addColorStop(0.6, "#e6edf7");
                        grad.addColorStop(1, "#c8d5e8");
                        ctx.strokeStyle = "rgba(255, 255, 255, 0.55)";
                    } else if (d > 0.35) {
                        grad.addColorStop(0, "#dbe5f3");
                        grad.addColorStop(1, "#9eb0c9");
                        ctx.strokeStyle = "rgba(219, 229, 243, 0.35)";
                    } else {
                        grad.addColorStop(0, "#a9b9cf");
                        grad.addColorStop(1, "#7486a1");
                        ctx.strokeStyle = "rgba(169, 185, 207, 0.25)";
                    }
                    ctx.fillStyle = grad;
                    ctx.fill();
                }
                ctx.lineWidth = Math.max(0.55, sw * 0.42);
                ctx.stroke();
                ctx.restore();
            }

            function drawSolidClouds(isStorm, flashStrength, boltOriginX, filterDepthMin, filterDepthMax) {
                const lo = filterDepthMin !== undefined ? filterDepthMin : -1.0;
                const hi = filterDepthMax !== undefined ? filterDepthMax : 2.0;
                for (let i = 0; i < sim.clouds.length; i++) {
                    const c = sim.clouds[i];
                    if (c.depth < lo || c.depth >= hi) continue;
                    drawSolidCloud(c, isStorm, flashStrength, boltOriginX);
                }
            }

            function drawStar(sx, sy, r, alpha) {
                ctx.save();
                ctx.globalAlpha *= alpha;
                ctx.fillStyle = moonInk;
                ctx.beginPath();
                ctx.moveTo(sx, sy - r);
                ctx.quadraticCurveTo(sx, sy, sx + r, sy);
                ctx.quadraticCurveTo(sx, sy, sx, sy + r);
                ctx.quadraticCurveTo(sx, sy, sx - r, sy);
                ctx.quadraticCurveTo(sx, sy, sx, sy - r);
                ctx.closePath();
                ctx.fill();
                ctx.restore();
            }

            function drawSun(cx, cy, rCore, rOuter, rot, rayCount) {
                ctx.save();
                const halo = ctx.createRadialGradient(cx, cy, rCore * 0.25, cx, cy, rOuter * 1.12);
                halo.addColorStop(0, "rgba(255, 212, 59, 0.34)");
                halo.addColorStop(1, "rgba(255, 212, 59, 0)");
                ctx.fillStyle = halo;
                ctx.beginPath();
                ctx.arc(cx, cy, rOuter * 1.12, 0, tau);
                ctx.fill();

                const sunGrad = ctx.createRadialGradient(cx - rCore * 0.28, cy - rCore * 0.28, rCore * 0.1, cx, cy, rCore);
                sunGrad.addColorStop(0, "#fff1a8");
                sunGrad.addColorStop(0.58, "#ffd43b");
                sunGrad.addColorStop(1, "#ff9f1a");
                ctx.fillStyle = sunGrad;
                ctx.beginPath();
                ctx.arc(cx, cy, rCore, 0, tau);
                ctx.fill();

                ctx.strokeStyle = sunInk;
                ctx.lineWidth = Math.max(1.35, sw * 1.05);
                for (let i = 0; i < rayCount; i++) {
                    const a = rot + (i * tau) / rayCount;
                    const r0 = rCore + 2.0;
                    const r1 = rOuter;
                    ctx.beginPath();
                    ctx.moveTo(cx + Math.cos(a) * r0, cy + Math.sin(a) * r0);
                    ctx.lineTo(cx + Math.cos(a) * r1, cy + Math.sin(a) * r1);
                    ctx.stroke();
                }
                ctx.restore();
            }

            function drawMoon(cx, cy, r) {
                ctx.save();
                const glow = ctx.createRadialGradient(cx - r * 0.15, cy, r * 0.1, cx, cy, r * 1.5);
                glow.addColorStop(0, "rgba(239, 208, 122, 0.25)");
                glow.addColorStop(1, "rgba(239, 208, 122, 0)");
                ctx.fillStyle = glow;
                ctx.beginPath();
                ctx.arc(cx, cy, r * 1.5, 0, tau);
                ctx.fill();

                ctx.save();
                ctx.fillStyle = moonInk;
                ctx.globalAlpha = 0.24;
                ctx.beginPath();
                ctx.arc(cx, cy, r, Math.PI * 0.2, Math.PI * 1.35);
                ctx.bezierCurveTo(cx - r * 0.1, cy + r * 0.35, cx + r * 0.35, cy - r * 0.1, cx + r * Math.cos(Math.PI * 0.2), cy + r * Math.sin(Math.PI * 0.2));
                ctx.fill();
                ctx.restore();

                ctx.strokeStyle = moonInk;
                ctx.lineWidth = sw;
                ctx.beginPath();
                ctx.arc(cx, cy, r, Math.PI * 0.12, Math.PI * 1.38);
                ctx.bezierCurveTo(cx - r * 0.08, cy + r * 0.42, cx + r * 0.42, cy - r * 0.08, cx + r * Math.cos(Math.PI * 0.12), cy + r * Math.sin(Math.PI * 0.12));
                ctx.stroke();
                ctx.restore();
            }

            if (n === "weather-clear") {
                drawSun(12, 12, 4.9, 10.1, 0, 8);
                ctx.restore();
                return;
            }

            if (n === "weather-clear-night") {
                drawMoon(12.2, 12.6, 6.2);
                for (let i = 0; i < Math.min(3, sim.stars.length); i++) {
                    const st = sim.stars[i];
                    const tw = glyph.animated ? (0.35 + 0.65 * Math.pow(Math.max(0, Math.sin(sec * st.speed + st.phase)), 2)) : 0.8;
                    drawStar(st.x, st.y, st.maxR * (0.45 + 0.55 * tw), 0.3 + 0.7 * tw);
                }
                ctx.restore();
                return;
            }

            if (n === "weather-few-clouds") {
                drawSun(15.2, 7.6, 3.6, 6.9, 0, 8);
                drawSolidClouds(false, 0, 12);
                ctx.restore();
                return;
            }

            if (n === "weather-few-clouds-night") {
                drawMoon(15.6, 7.6, 4.4);
                const tw = glyph.animated ? (0.4 + 0.6 * Math.abs(Math.sin(sec * 2.1))) : 0.85;
                drawStar(7.4, 4.4, 1.7, tw);
                drawSolidClouds(false, 0, 12);
                ctx.restore();
                return;
            }

            if (n === "weather-fog") {
                drawSolidClouds(false, 0, 12);
                ctx.lineWidth = sw * 0.9;
                for (let b = 0; b < sim.fogs.length; b++) {
                    const fg = sim.fogs[b];
                    ctx.strokeStyle = fogInk;
                    ctx.globalAlpha = fg.alpha;
                    ctx.beginPath();
                    ctx.moveTo(fg.x, fg.y);
                    ctx.lineTo(fg.x + fg.len, fg.y);
                    ctx.stroke();
                }
                ctx.globalAlpha = 1.0;
                ctx.restore();
                return;
            }

            function drawRainDrops() {
                for (let i = 0; i < sim.drops.length; i++) {
                    const d = sim.drops[i];
                    const speedNorm = Math.sqrt(d.vx * d.vx + d.vy * d.vy) || 1.0;
                    const ux = (d.vx / speedNorm) * d.len;
                    const uy = (d.vy / speedNorm) * d.len;
                    const fadeBot = Math.max(0, Math.min(1, (23.0 - d.y) / 2.2));
                    const grad = ctx.createLinearGradient(d.x, d.y, d.x + ux, d.y + uy);
                    grad.addColorStop(0, rainTip);
                    grad.addColorStop(1, rainInk);
                    ctx.strokeStyle = grad;
                    ctx.lineWidth = d.width;
                    ctx.globalAlpha = d.alpha * fadeBot;
                    ctx.beginPath();
                    ctx.moveTo(d.x, d.y);
                    ctx.lineTo(d.x + ux, d.y + uy);
                    ctx.stroke();
                }
                ctx.globalAlpha = 1.0;
            }

            if (n === "weather-showers" || n === "weather-showers-scattered") {
                drawSolidClouds(false, 0, 12, -1, 0.55);
                drawRainDrops();
                drawSolidClouds(false, 0, 12, 0.55, 2.0);
                ctx.restore();
                return;
            }

            if (n === "weather-snow") {
                drawSolidClouds(false, 0, 12, -1, 0.55);
                for (let i = 0; i < sim.flakes.length; i++) {
                    const f = sim.flakes[i];
                    const fade = Math.max(0, Math.min(1, (23.0 - f.y) / 2.0));
                    ctx.fillStyle = snowInk;
                    ctx.globalAlpha = f.alpha * fade;
                    ctx.beginPath();
                    ctx.arc(f.x, f.y, f.radius, 0, tau);
                    ctx.fill();
                }
                ctx.globalAlpha = 1.0;
                drawSolidClouds(false, 0, 12, 0.55, 2.0);
                ctx.restore();
                return;
            }

            if (n === "weather-storm") {
                const b = sim.activeBolt;
                let flash = 0.0;
                if (!glyph.animated) {
                    flash = 0.95;
                } else if (b) {
                    const u = b.age / Math.max(0.01, b.life);
                    if (b.doublePulse) {
                        if (u < 0.30) flash = Math.sin((u / 0.30) * Math.PI);
                        else if (u >= 0.44 && u <= 0.94) flash = 0.84 * Math.sin(((u - 0.44) / 0.50) * Math.PI);
                    } else {
                        flash = Math.sin(u * Math.PI);
                    }
                }
                const bx = b ? b.originX : 12.2;
                const by = b ? b.originY : 11.2;

                drawSolidClouds(true, flash, bx, -1, 0.55);
                drawRainDrops();

                function drawBoltPolyline(pts, haloW, midW, coreW) {
                    if (!pts || pts.length < 2) return;
                    const trace = () => {
                        ctx.beginPath();
                        ctx.moveTo(pts[0].x, pts[0].y);
                        for (let j = 1; j < pts.length; j++) ctx.lineTo(pts[j].x, pts[j].y);
                    };
                    ctx.strokeStyle = "#f59e0b";
                    ctx.lineWidth = haloW;
                    ctx.globalAlpha = flash * 0.44;
                    trace();
                    ctx.stroke();

                    ctx.strokeStyle = "#fde047";
                    ctx.lineWidth = midW;
                    ctx.globalAlpha = Math.min(1.0, flash * 0.96);
                    trace();
                    ctx.stroke();

                    ctx.strokeStyle = "#fffef2";
                    ctx.lineWidth = coreW;
                    ctx.globalAlpha = Math.min(1.0, flash * 1.12);
                    trace();
                    ctx.stroke();
                }

                const staticPts = [{x: 12.2, y: 9.8}, {x: 14.3, y: 12.9}, {x: 10.1, y: 15.8}, {x: 14.2, y: 18.6}, {x: 11.4, y: 20.8}, {x: 12.4, y: 22.6}];
                const staticBranch = [{x: 10.1, y: 16.0}, {x: 7.7, y: 18.6}, {x: 6.2, y: 21.3}];
                const boltPts = (b && b.pts && b.pts.length >= 2) ? b.pts : (!glyph.animated ? staticPts : null);
                const boltBranch = (b && b.branch && b.branch.length >= 2) ? b.branch : (!glyph.animated ? staticBranch : null);

                if (flash > 0.04) {
                    const glow = ctx.createRadialGradient(bx, by + 4.8, 0.4, bx, by + 4.8, 9.8);
                    glow.addColorStop(0, "rgba(255, 248, 175, " + (0.50 * flash).toFixed(2) + ")");
                    glow.addColorStop(0.55, "rgba(253, 224, 71, " + (0.20 * flash).toFixed(2) + ")");
                    glow.addColorStop(1, "rgba(255, 214, 10, 0)");
                    ctx.fillStyle = glow;
                    ctx.beginPath();
                    ctx.arc(bx, by + 4.8, 9.8, 0, tau);
                    ctx.fill();

                    if (boltPts) {
                        ctx.save();
                        drawBoltPolyline(
                            boltPts,
                            Math.max(3.2, sw * 2.35),
                            Math.max(2.15, sw * 1.55),
                            Math.max(1.25, sw * 0.90)
                        );
                        drawBoltPolyline(
                            boltBranch,
                            Math.max(2.0, sw * 1.45),
                            Math.max(1.4, sw * 1.0),
                            Math.max(0.85, sw * 0.60)
                        );
                        ctx.restore();
                    }
                }

                ctx.globalAlpha = 1.0;
                drawSolidClouds(true, flash, bx, 0.55, 2.0);
                ctx.restore();
                return;
            }

            drawSolidClouds(false, 0, 12);
            ctx.restore();
        }
    }
}
