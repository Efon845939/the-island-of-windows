// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import "IslandStyle.js" as Style

Item {
    id: root
    property string agent: ""
    property string stateName: "working"
    property bool animated: true
    property color accentColor: Style.gold
    property real markSize: 18

    implicitWidth: markSize
    implicitHeight: markSize
    width: markSize
    height: markSize

    readonly property string normAgent: {
        const a = String(agent || "").trim().toLowerCase();
        if (a.indexOf("claude") >= 0) return "claude";
        if (a.indexOf("antigravity") >= 0) return "antigravity";
        if (a.indexOf("codex") >= 0 || a.indexOf("openai") >= 0 || a.indexOf("chatgpt") >= 0) return "codex";
        if (a.indexOf("ollama") >= 0) return "ollama";
        return "generic";
    }
    readonly property string normState: String(stateName || "working").toLowerCase()

    // Official cycle lengths: Claude sprite cadence, Antigravity 4s Czi float+ripple, OpenAI 2.2s shimmer.
    readonly property int cycleMs: normAgent === "antigravity" ? 4000
        : normAgent === "codex" ? 2200
        : 3000

    // Official Claude spark sprite metadata matching assets/claude-*.svg (100x100 per frame).
    readonly property string claudeSpriteSource: {
        if (normState === "writing") return "assets/claude-writing.svg";
        if (normState === "command" || normState === "subagent") return "assets/claude-orbiting.svg";
        return "assets/claude-thinking.svg";
    }
    readonly property int claudeFrameCount: {
        if (normState === "writing") return 8;
        if (normState === "command" || normState === "subagent") return 18;
        return 9;
    }
    readonly property int claudeStaticFrame: (claudeSpriteSource.indexOf("thinking") >= 0) ? 4 : 0
    property real phase: 0
    property real shimmerU: 0.5
    property real codexSpinDeg: 0
    property int claudeFrame: claudeStaticFrame

    function cubicEase4021(t) {
        // Matches OpenAI official cubic-bezier(0.4, 0, 0.2, 1) curve smoothly on t in [0..1]
        const u = Math.max(0.0, Math.min(1.0, t));
        const inv = 1.0 - u;
        return 3.0 * inv * inv * u * 0.06 + 3.0 * inv * u * u * 0.96 + u * u * u;
    }

    function syncClock() {
        const count = Math.max(1, root.claudeFrameCount);
        if (!root.animated) {
            phase = 0;
            shimmerU = 0.52;
            codexSpinDeg = 0;
            claudeFrame = claudeStaticFrame;
            return;
        }
        const now = Date.now();
        const cyc = Math.max(100, root.cycleMs);
        const unit = (now % cyc) / cyc;
        phase = unit * Math.PI * 2;
        shimmerU = cubicEase4021(unit);
        codexSpinDeg = ((now % 13200) / 13200.0) * 360.0;
        if (claudeSpriteSource.indexOf("thinking") >= 0) {
            const seq = [0, 1, 2, 3, 5, 6, 7, 8];
            claudeFrame = seq[Math.floor(now / 155) % seq.length];
        } else {
            claudeFrame = Math.floor(now / 155) % count;
        }
    }

    // Shared wall-clock tick ensures live panel pill & closing mirror transition stay pixel-identical with zero freeze.
    Timer {
        id: wallClockTimer
        interval: 16
        repeat: true
        running: root.visible && root.animated
        onTriggered: root.syncClock()
    }

    Component.onCompleted: syncClock()
    onVisibleChanged: {
        syncClock();
        if (canvas.visible) canvas.requestPaint();
    }
    onPhaseChanged: {
        if (canvas.visible) canvas.requestPaint();
    }
    onAgentChanged: {
        syncClock();
        if (canvas.visible) canvas.requestPaint();
    }
    onStateNameChanged: {
        syncClock();
        if (canvas.visible) canvas.requestPaint();
    }
    onAnimatedChanged: {
        syncClock();
        if (canvas.visible) canvas.requestPaint();
    }
    onWidthChanged: if (canvas.visible) canvas.requestPaint()
    onHeightChanged: if (canvas.visible) canvas.requestPaint()

    // 1. Official Claude spark sprite animation (terracotta #d97757, integer-pixel clipped strip)
    Item {
        id: claudeSpriteWrap
        objectName: "claudeLogoSprite"
        visible: root.normAgent === "claude"
        anchors.centerIn: parent
        readonly property int cellPx: Math.max(8, Math.round(root.markSize))
        width: cellPx
        height: cellPx
        clip: true
        Image {
            id: claudeStripImg
            x: 0
            y: -Math.max(0, Math.min(root.claudeFrameCount - 1, root.claudeFrame)) * claudeSpriteWrap.cellPx
            width: claudeSpriteWrap.cellPx
            height: claudeSpriteWrap.cellPx * root.claudeFrameCount
            source: root.normAgent === "claude" ? Qt.resolvedUrl(root.claudeSpriteSource) : ""
            sourceSize.width: claudeSpriteWrap.cellPx * 2
            sourceSize.height: claudeSpriteWrap.cellPx * root.claudeFrameCount * 2
            fillMode: Image.Stretch
            smooth: true
            mipmap: true
            asynchronous: false
        }
    }

    // 2. Official ChatGPT / OpenAI Blossom Knot (exact 21x21 SVG path + 2.2s 112-deg shimmer + seamless spin)
    Item {
        id: codexBlossomWrap
        objectName: "chatgptLogoMark"
        visible: root.normAgent === "codex"
        anchors.fill: parent

        readonly property real breath: root.animated ? (1.0 + 0.035 * Math.sin(root.phase)) : 1.0
        readonly property real auraAlpha: root.animated ? (0.20 + 0.12 * Math.sin(root.phase)) : 0.22
        readonly property real shimmerCenter: root.animated ? (-0.35 + root.shimmerU * 1.70) : 0.48
        readonly property real beamHalf: 0.34
        readonly property real theta: 112.0 * Math.PI / 180.0 - (root.codexSpinDeg * Math.PI / 180.0)
        readonly property real dx: Math.cos(theta)
        readonly property real dy: Math.sin(theta)

        // Subtle OpenAI teal radial halo behind the crisp white-mint blossom
        Rectangle {
            anchors.centerIn: parent
            width: Math.max(8, root.width * 0.94)
            height: width
            radius: width * 0.5
            color: "#10a37f"
            opacity: codexBlossomWrap.auraAlpha * 0.55
        }
        Rectangle {
            anchors.centerIn: parent
            width: Math.max(6, root.width * 0.62)
            height: width
            radius: width * 0.5
            color: "#6ee7b7"
            opacity: codexBlossomWrap.auraAlpha * 0.45
        }

        // Exact OpenAI Blossom vector rotated about true optical center (10.402, 10.091)
        Item {
            id: codexSpinContainer
            anchors.centerIn: parent
            width: root.width
            height: root.height
            rotation: root.codexSpinDeg
            scale: codexBlossomWrap.breath

            Shape {
                id: codexShape
                objectName: "chatgptBlossomShape"
                readonly property real svgScale: Math.min(codexSpinContainer.width, codexSpinContainer.height) / 18.6
                width: 21
                height: 21
                x: codexSpinContainer.width * 0.5 - 10.402 * svgScale
                y: codexSpinContainer.height * 0.5 - 10.091 * svgScale
                transformOrigin: Item.TopLeft
                scale: svgScale
                antialiasing: true
                smooth: true

                ShapePath {
                    strokeWidth: -1
                    strokeColor: "transparent"
                    fillGradient: LinearGradient {
                        id: shimmerGrad
                        readonly property real c: codexBlossomWrap.shimmerCenter
                        readonly property real h: codexBlossomWrap.beamHalf
                        x1: 10.402 - codexBlossomWrap.dx * 10.0
                        y1: 10.091 - codexBlossomWrap.dy * 10.0
                        x2: 10.402 + codexBlossomWrap.dx * 10.0
                        y2: 10.091 + codexBlossomWrap.dy * 10.0
                        GradientStop { position: Math.max(0.0, Math.min(1.0, shimmerGrad.c - shimmerGrad.h)); color: "#cfd8e3" }
                        GradientStop { position: Math.max(0.0, Math.min(1.0, shimmerGrad.c - shimmerGrad.h * 0.45)); color: "#d1fae5" }
                        GradientStop { position: Math.max(0.0, Math.min(1.0, shimmerGrad.c)); color: "#ffffff" }
                        GradientStop { position: Math.max(0.0, Math.min(1.0, shimmerGrad.c + shimmerGrad.h * 0.45)); color: "#a7f3d0" }
                        GradientStop { position: Math.max(0.0, Math.min(1.0, shimmerGrad.c + shimmerGrad.h)); color: "#cfd8e3" }
                    }
                    PathSvg {
                        path: "M11.6475 18.3409C11.0975 18.3409 10.575 18.2364 10.08 18.0274C9.58502 17.8184 9.14502 17.5269 8.76002 17.1529C8.34202 17.2959 7.90751 17.3674 7.45651 17.3674C6.71951 17.3674 6.03751 17.1859 5.41051 16.8229C4.78351 16.4599 4.27751 15.9649 3.89251 15.3379C3.51851 14.7109 3.33151 14.0124 3.33151 13.2424C3.33151 12.9234 3.37551 12.5769 3.46351 12.2029C3.02351 11.7959 2.68251 11.3284 2.44051 10.8004C2.19851 10.2614 2.07751 9.70044 2.07751 9.11744C2.07751 8.52344 2.20401 7.95144 2.45701 7.40144C2.71001 6.85144 3.06201 6.37844 3.51301 5.98244C3.97501 5.57544 4.50851 5.29494 5.11351 5.14094C5.23451 4.51394 5.48751 3.95294 5.87251 3.45794C6.26851 2.95194 6.75252 2.55594 7.32452 2.26994C7.89652 1.98394 8.50702 1.84094 9.15602 1.84094C9.70602 1.84094 10.2285 1.94544 10.7235 2.15444C11.2185 2.36344 11.6585 2.65494 12.0435 3.02894C12.4615 2.88594 12.896 2.81444 13.347 2.81444C14.084 2.81444 14.766 2.99594 15.393 3.35894C16.02 3.72194 16.5205 4.21694 16.8945 4.84394C17.2795 5.47094 17.472 6.16944 17.472 6.93944C17.472 7.25844 17.428 7.60494 17.34 7.97894C17.78 8.38594 18.121 8.85894 18.363 9.39794C18.605 9.92594 18.726 10.4814 18.726 11.0644C18.726 11.6584 18.5995 12.2304 18.3465 12.7804C18.0935 13.3304 17.736 13.8089 17.274 14.2159C16.823 14.6119 16.295 14.8869 15.69 15.0409C15.569 15.6679 15.3105 16.2289 14.9145 16.7239C14.5295 17.2299 14.051 17.6259 13.479 17.9119C12.907 18.1979 12.2965 18.3409 11.6475 18.3409ZM7.57201 16.2784C8.12201 16.2784 8.60051 16.1629 9.00751 15.9319L12.1095 14.1499C12.2195 14.0729 12.2745 13.9684 12.2745 13.8364V12.4174L8.28152 14.7109C8.03952 14.8539 7.79751 14.8539 7.55552 14.7109L4.43701 12.9124C4.43701 12.9454 4.43151 12.9839 4.42051 13.0279C4.42051 13.0719 4.42051 13.1379 4.42051 13.2259C4.42051 13.7869 4.55252 14.3039 4.81651 14.7769C5.09152 15.2389 5.47101 15.6019 5.95501 15.8659C6.43901 16.1409 6.97801 16.2784 7.57201 16.2784ZM7.73701 13.5889C7.80301 13.6219 7.86351 13.6384 7.91851 13.6384C7.97351 13.6384 8.02852 13.6219 8.08352 13.5889L9.32101 12.8794L5.34451 10.5694C5.10251 10.4264 4.98151 10.2119 4.98151 9.92594V6.34544C4.43151 6.58744 3.99151 6.96144 3.66151 7.46744C3.33151 7.96244 3.16651 8.51244 3.16651 9.11744C3.16651 9.65644 3.30401 10.1734 3.57901 10.6684C3.85401 11.1634 4.21151 11.5374 4.65151 11.7904L7.73701 13.5889ZM11.6475 17.2519C12.2305 17.2519 12.7585 17.1199 13.2315 16.8559C13.7045 16.5919 14.0785 16.2289 14.3535 15.7669C14.6285 15.3049 14.766 14.7879 14.766 14.2159V10.6519C14.766 10.5199 14.711 10.4209 14.601 10.3549L13.347 9.62894V14.2324C13.347 14.5184 13.226 14.7329 12.984 14.8759L9.86551 16.6744C10.4045 17.0594 10.9985 17.2519 11.6475 17.2519ZM12.2745 11.2129V8.96894L10.41 7.91294L8.52902 8.96894V11.2129L10.41 12.2689L12.2745 11.2129ZM7.45651 5.94944C7.45651 5.66344 7.57752 5.44894 7.81952 5.30594L10.938 3.50744C10.399 3.12244 9.80502 2.92994 9.15602 2.92994C8.57302 2.92994 8.04501 3.06194 7.57201 3.32594C7.09902 3.58994 6.72502 3.95294 6.45002 4.41494C6.18602 4.87694 6.05401 5.39394 6.05401 5.96594V9.51344C6.05401 9.64544 6.10901 9.74994 6.21902 9.82694L7.45651 10.5529V5.94944ZM15.8385 13.8364C16.3885 13.5944 16.823 13.2204 17.142 12.7144C17.472 12.2084 17.637 11.6584 17.637 11.0644C17.637 10.5254 17.4995 10.0084 17.2245 9.51344C16.9495 9.01844 16.592 8.64444 16.152 8.39144L13.0665 6.60944C13.0005 6.56544 12.94 6.54894 12.885 6.55994C12.83 6.55994 12.775 6.57644 12.72 6.60944L11.4825 7.30244L15.4755 9.62894C15.5965 9.69494 15.6845 9.78294 15.7395 9.89294C15.8055 9.99194 15.8385 10.1129 15.8385 10.2559V13.8364ZM12.522 5.45444C12.764 5.30044 13.006 5.30044 13.248 5.45444L16.383 7.28594C16.383 7.20894 16.383 7.10994 16.383 6.98894C16.383 6.46094 16.251 5.96044 15.987 5.48744C15.734 5.00344 15.3655 4.61844 14.8815 4.33244C14.4085 4.04644 13.8585 3.90344 13.2315 3.90344C12.6815 3.90344 12.203 4.01894 11.796 4.24994L8.69402 6.03194C8.58402 6.10894 8.52902 6.21344 8.52902 6.34544V7.76444L12.522 5.45444Z"
                    }
                }
            }
        }
    }

    // 3. Antigravity (official oCn + EFs + Czi 4s antigravityFloat + ripple from Antigravity IDE) & Ollama/Generic
    Canvas {
        id: canvas
        objectName: "aiLogoCanvas"
        visible: root.normAgent !== "claude" && root.normAgent !== "codex"
        anchors.fill: parent
        antialiasing: true
        renderStrategy: Canvas.Cooperative

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            if (w <= 1 || h <= 1) return;
            ctx.clearRect(0, 0, w, h);

            const ag = root.normAgent;
            const p = root.animated ? root.phase : 0;
            const cx = w * 0.5;
            const cy = h * 0.5;
            const R = Math.min(w, h) * 0.5;

            if (ag === "antigravity") {
                // Exact Antigravity IDE @keyframes antigravityFloat (0% -> 0, 40%..60% -> top hover plateau, 100% -> 0)
                const unit = p / (Math.PI * 2);
                let floatFrac = 0.0;
                if (unit < 0.40) floatFrac = 0.5 - 0.5 * Math.cos((unit / 0.40) * Math.PI);
                else if (unit <= 0.60) floatFrac = 1.0;
                else floatFrac = 0.5 + 0.5 * Math.cos(((unit - 0.60) / 0.40) * Math.PI);
                const floatY = root.animated ? (h * 0.03 - floatFrac * h * 0.095) : 0;

                // Official EFs radialGlowGrad halo behind the floating arch
                const glow = ctx.createRadialGradient(cx, cy + floatY, R * 0.08, cx, cy, R * 0.98);
                glow.addColorStop(0, "rgba(49, 134, 255, " + (root.animated ? (0.34 - 0.14 * floatFrac).toFixed(2) : "0.26") + ")");
                glow.addColorStop(0.55, "rgba(99, 102, 241, 0.14)");
                glow.addColorStop(1, "rgba(49, 134, 255, 0)");
                ctx.fillStyle = glow;
                ctx.beginPath();
                ctx.arc(cx, cy, R * 0.98, 0, Math.PI * 2);
                ctx.fill();

                // Official Czi @keyframes ripple concentric gravity rings below the arch
                if (root.animated) {
                    const delays = [0.2, 0.525, 0.85];
                    for (let ri = 0; ri < delays.length; ri++) {
                        const rp = (unit + delays[ri]) % 1.0;
                        const rAlpha = rp < 0.10 ? (rp / 0.10) * 0.36 : 0.36 * (1.0 - (rp - 0.10) / 0.90);
                        const rScale = 0.38 + rp * 0.72;
                        ctx.save();
                        ctx.translate(cx, h * 0.88);
                        ctx.scale(1.0, 0.28);
                        ctx.strokeStyle = "rgba(116, 155, 255, " + Math.max(0, rAlpha).toFixed(3) + ")";
                        ctx.lineWidth = Math.max(0.9, R * 0.10);
                        ctx.beginPath();
                        ctx.arc(0, 0, R * 0.72 * rScale, 0, Math.PI * 2);
                        ctx.stroke();
                        ctx.restore();
                    }
                }

                // Exact official oCn arch geometry (viewBox 16 22 148 138 -> centered with headroom for float)
                const archScale = 0.88;
                const aw = w * archScale;
                const ah = h * archScale;
                const ox = (w - aw) * 0.5;
                const oy = (h - ah) * 0.44 + floatY;
                const sx = aw / 148.0;
                const sy = ah / 138.0;

                ctx.save();
                ctx.beginPath();
                function ax(vx) { return ox + (vx - 16.0) * sx; }
                function ay(vy) { return oy + (vy - 22.0) * sy; }
                ctx.moveTo(ax(144.248), ay(149.062));
                ctx.bezierCurveTo(ax(151.748), ay(154.688), ax(162.998), ay(150.938), ax(152.685), ay(140.625));
                ctx.bezierCurveTo(ax(121.748), ay(110.625), ax(128.31), ay(28.125), ax(89.8727), ay(28.125));
                ctx.bezierCurveTo(ax(51.4352), ay(28.125), ax(57.9977), ay(110.625), ax(27.0602), ay(140.625));
                ctx.bezierCurveTo(ax(15.8102), ay(151.875), ax(27.9977), ay(154.688), ax(35.4977), ay(149.062));
                ctx.bezierCurveTo(ax(64.5602), ay(129.375), ax(62.6852), ay(94.6875), ax(89.8727), ay(94.6875));
                ctx.bezierCurveTo(ax(117.06), ay(94.6875), ax(115.185), ay(129.375), ax(144.248), ay(149.062));
                ctx.closePath();
                ctx.clip();

                // Official oCn base #3186FF + swirling Google Antigravity multi-density color droplets (#FC413D, #00B95C, #FBBC04, #FFE432, #749BFF)
                ctx.fillStyle = "#3186ff";
                ctx.fillRect(0, 0, w, h);

                function drawFluidDrop(fx, fy, rxDrop, ryDrop, angRad, c0, c1, c2) {
                    ctx.save();
                    ctx.translate(fx, fy);
                    ctx.rotate(angRad);
                    ctx.scale(1.0, ryDrop / Math.max(1.0, rxDrop));
                    const g = ctx.createRadialGradient(0, 0, 0, 0, 0, rxDrop);
                    g.addColorStop(0, c0);
                    g.addColorStop(0.55, c1);
                    g.addColorStop(1, c2);
                    ctx.fillStyle = g;
                    ctx.beginPath();
                    ctx.arc(0, 0, rxDrop, 0, Math.PI * 2);
                    ctx.fill();
                    ctx.restore();
                }

                const drops = [
                    { fx: 0.50 + 0.22 * Math.sin(p + 0.4),       fy: 0.56 + 0.25 * Math.cos(p * 2.0 + 0.7), rx: R * 0.70, ry: R * 0.52, a: p * 0.5,       c0: "rgba(49, 134, 255, 0.92)",  c1: "rgba(49, 134, 255, 0.50)", c2: "rgba(49, 134, 255, 0)" },
                    { fx: 0.44 + 0.24 * Math.cos(p + 1.9),       fy: 0.44 + 0.26 * Math.sin(p * 2.0 + 2.2), rx: R * 0.56, ry: R * 0.42, a: -p * 0.6,      c0: "rgba(116, 155, 255, 0.90)", c1: "rgba(49, 134, 255, 0.42)", c2: "rgba(49, 134, 255, 0)" },
                    { fx: 0.54 + 0.24 * Math.cos(p + 0.2),       fy: 0.36 + 0.26 * Math.sin(p + 1.4),       rx: R * 0.52, ry: R * 0.38, a: p * 0.8 + 0.4, c0: "rgba(252, 65, 61, 0.96)",   c1: "rgba(252, 65, 61, 0.50)",  c2: "rgba(252, 65, 61, 0)" },
                    { fx: 0.44 - 0.22 * Math.sin(p * 2.0 + 1.5), fy: 0.50 + 0.24 * Math.cos(p + 2.7),       rx: R * 0.42, ry: R * 0.30, a: -p + 1.1,      c0: "rgba(234, 67, 53, 0.84)",   c1: "rgba(252, 65, 61, 0.40)",  c2: "rgba(252, 65, 61, 0)" },
                    { fx: 0.46 + 0.25 * Math.sin(p + 2.5),       fy: 0.46 - 0.25 * Math.cos(p * 2.0 + 0.3), rx: R * 0.50, ry: R * 0.36, a: p * 0.7 - 0.5, c0: "rgba(0, 185, 92, 0.96)",    c1: "rgba(0, 185, 92, 0.48)",   c2: "rgba(0, 185, 92, 0)" },
                    { fx: 0.50 - 0.22 * Math.cos(p * 2.0 + 2.1), fy: 0.32 + 0.24 * Math.sin(p + 3.4),       rx: R * 0.40, ry: R * 0.29, a: -p * 0.8 + 0.2,c0: "rgba(255, 228, 50, 0.96)",  c1: "rgba(251, 188, 4, 0.50)",  c2: "rgba(251, 188, 4, 0)" }
                ];
                for (let i = 0; i < drops.length; i++) {
                    const d = drops[i];
                    drawFluidDrop(ox + aw * d.fx, oy + ah * d.fy, d.rx, d.ry, d.a, d.c0, d.c1, d.c2);
                }

                ctx.restore();
                return;
            }

            // Ollama / generic: clean rotating luminous progress arc around the centered app mark.
            const orbitR = R * 0.84;
            ctx.lineCap = "round";
            ctx.strokeStyle = "rgba(255, 255, 255, 0.16)";
            ctx.lineWidth = Math.max(1.3, R * 0.16);
            ctx.beginPath();
            ctx.arc(cx, cy, orbitR, 0, Math.PI * 2);
            ctx.stroke();

            const arcStart = p - Math.PI * 0.5;
            const arcSpan = root.animated ? (Math.PI * (0.72 + 0.28 * Math.sin(p))) : Math.PI * 1.1;
            ctx.strokeStyle = root.accentColor;
            ctx.lineWidth = Math.max(1.5, R * 0.18);
            ctx.beginPath();
            ctx.arc(cx, cy, orbitR, arcStart, arcStart + arcSpan);
            ctx.stroke();

            if (ag === "generic") {
                const dotR = R * (0.28 + (root.animated ? 0.08 * Math.sin(p * 2) : 0));
                ctx.fillStyle = root.accentColor;
                ctx.beginPath();
                ctx.arc(cx, cy, dotR, 0, Math.PI * 2);
                ctx.fill();
            }
        }
    }

    Kirigami.Icon {
        id: ollamaCenterIcon
        visible: root.normAgent === "ollama"
        anchors.centerIn: parent
        width: Math.max(10, Math.round(root.width * 0.58))
        height: width
        source: "ollama"
        fallback: "applications-science"
    }
}
