import QtQuick
import "../Singletons"

Item {
    id: root

    property string modeOverride: ""
    property bool compact: false
    property bool showHudLabel: true

    readonly property string activeMode: modeOverride !== "" ? modeOverride : Config.visualizerMode

    // Particle pool for audio-reactive pixel particles & matrix mode
    property var particles: []
    property real idlePhase: 0.0
    property real orbitAngle: 0.0

    function spawnParticles(count: int, energy: real): void {
        if (!Config.audioParticles && activeMode !== "matrix") return;
        const w = Math.max(64, canvas.width);
        const h = Math.max(48, canvas.height);
        const list = particles.slice();
        const maxPool = compact ? 28 : 72;
        for (let i = 0; i < count && list.length < maxPool; i++) {
            const bandPick = Math.random();
            let col = Theme.animatedAccent.toString();
            if (bandPick > 0.72) col = Theme.tertiary.toString();
            else if (bandPick > 0.38) col = Theme.animatedSecondary.toString();
            list.push({
                x: Math.random() * w,
                y: activeMode === "matrix" ? h - 4 : (h * (0.35 + Math.random() * 0.55)),
                vx: (Math.random() - 0.5) * (1.2 + energy * 2.4),
                vy: -(1.0 + Math.random() * 2.6 + energy * 3.5),
                life: 1.0,
                decay: 0.018 + Math.random() * 0.025,
                size: (compact ? 2 : 3) + (Math.random() > 0.7 ? 2 : 0),
                color: col
            });
        }
        particles = list;
    }

    function stepParticles(): void {
        if (particles.length === 0) return;
        const next = [];
        const boost = 1.0 + AudioService.bass * 1.4;
        for (let i = 0; i < particles.length; i++) {
            const p = particles[i];
            p.x += p.vx;
            p.y += p.vy * boost;
            p.life -= p.decay;
            if (p.life > 0.04 && p.y > -10) {
                next.push(p);
            }
        }
        particles = next;
    }

    Connections {
        target: AudioService
        function onFrameCounterChanged(): void {
            if (!root.visible) return;
            root.orbitAngle += 0.03 + AudioService.rms * 0.08 * Config.animationIntensity;
            if (AudioService.active) {
                if (root.activeMode === "matrix") {
                    const spawn = Math.round(1 + (AudioService.rms * 5 + AudioService.beat * 6) * Config.animationIntensity);
                    root.spawnParticles(spawn, AudioService.rms);
                } else if (Config.audioParticles && AudioService.beat > 0.38) {
                    root.spawnParticles(Math.round(2 + AudioService.beat * 4), AudioService.beat);
                }
            }
            root.stepParticles();
            canvas.requestPaint();
        }
    }

    // Idle animation timer when PipeWire stream is silent/inactive
    Timer {
        id: idleTimer
        interval: 90
        repeat: true
        running: root.visible && !AudioService.active && Config.showIdleSprites
        onTriggered: {
            root.idlePhase += 0.14 * Math.max(0.25, Config.animationIntensity);
            root.stepParticles();
            canvas.requestPaint();
        }
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: false

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            const w = Math.floor(width);
            const h = Math.floor(height);
            if (w <= 0 || h <= 0) return;

            ctx.clearRect(0, 0, w, h);

            // Subtle pixel dot-matrix backdrop
            ctx.fillStyle = Qt.rgba(1, 1, 1, 0.025).toString();
            const gStep = root.compact ? 10 : 14;
            for (let gx = 4; gx < w; gx += gStep) {
                for (let gy = 4; gy < h; gy += gStep) {
                    ctx.fillRect(gx, gy, 1, 1);
                }
            }

            if (!AudioService.active && Config.showIdleSprites) {
                drawIdlePixelScene(ctx, w, h);
                drawParticles(ctx);
                return;
            }

            const mode = root.activeMode;
            if (mode === "waveform") {
                drawWaveform(ctx, w, h, false);
            } else if (mode === "orbit") {
                drawOrbit(ctx, w, h);
            } else if (mode === "matrix") {
                drawMatrix(ctx, w, h);
            } else if (mode === "dual") {
                drawSpectrum(ctx, w, h, true);
                drawWaveform(ctx, w, h, true);
            } else {
                drawSpectrum(ctx, w, h, false);
            }

            drawParticles(ctx);
        }

        function drawParticles(ctx: var): void {
            const list = root.particles;
            for (let i = 0; i < list.length; i++) {
                const p = list[i];
                ctx.globalAlpha = Math.max(0, Math.min(1, p.life));
                ctx.fillStyle = p.color;
                const px = Math.round(p.x / 2) * 2;
                const py = Math.round(p.y / 2) * 2;
                ctx.fillRect(px, py, p.size, p.size);
            }
            ctx.globalAlpha = 1.0;
        }

        function drawSpectrum(ctx: var, w: int, h: int, halfHeight: bool): void {
            const bars = AudioService.bars;
            const peaks = AudioService.peaks;
            const n = bars && bars.length > 0 ? bars.length : Config.barCount;
            const gap = root.compact ? 2 : 3;
            const barW = Math.max(3, Math.floor((w - gap * (n - 1)) / n));
            const totalW = n * barW + (n - 1) * gap;
            const startX = Math.floor((w - totalW) / 2);

            const segH = root.compact ? 3 : 4;
            const segGap = root.compact ? 1 : 2;
            const stepY = segH + segGap;

            const mirror = Config.mirrorSpectrum && !halfHeight && !root.compact;
            const baseY = mirror ? Math.floor(h / 2) : h - 2;
            const maxBarH = mirror ? Math.floor(h / 2) - 4 : (halfHeight ? Math.floor(h * 0.56) : h - 6);

            const cLow = Theme.animatedAccent.toString();
            const cMid = Theme.animatedSecondary.toString();
            const cHigh = Theme.tertiary.toString();

            for (let i = 0; i < n; i++) {
                const val = bars && i < bars.length ? bars[i] : 0.0;
                const pk = peaks && i < peaks.length ? peaks[i] : 0.0;
                const x = startX + i * (barW + gap);
                const litH = Math.round(val * maxBarH);
                const segCount = Math.floor(litH / stepY);

                for (let s = 0; s < segCount; s++) {
                    const ratio = (s * stepY) / Math.max(1, maxBarH);
                    if (ratio > 0.78) ctx.fillStyle = cHigh;
                    else if (ratio > 0.42) ctx.fillStyle = cMid;
                    else ctx.fillStyle = cLow;

                    const yUp = baseY - (s + 1) * stepY;
                    ctx.fillRect(x, yUp, barW, segH);

                    if (mirror) {
                        const yDn = baseY + s * stepY + 2;
                        ctx.globalAlpha = 0.45;
                        ctx.fillRect(x, yDn, barW, segH);
                        ctx.globalAlpha = 1.0;
                    }
                }

                // Crisp peak-hold pixel cap
                if (pk > 0.03) {
                    const pkY = Math.max(2, baseY - Math.round(pk * maxBarH) - segH);
                    ctx.fillStyle = Theme.textPrimary.toString();
                    ctx.fillRect(x, pkY, barW, Math.max(2, segH - 1));
                }
            }
        }

        function drawWaveform(ctx: var, w: int, h: int, topBand: bool): void {
            const wave = AudioService.wave;
            const n = wave && wave.length > 1 ? wave.length : 64;
            const cy = topBand ? Math.floor(h * 0.25) : Math.floor(h * 0.5);
            const amp = topBand ? Math.floor(h * 0.20) : Math.floor(h * 0.42);
            const pxSize = root.compact ? 2 : 4;

            // Center baseline
            ctx.fillStyle = Qt.rgba(1, 1, 1, 0.08).toString();
            ctx.fillRect(0, cy, w, 1);

            const cPrimary = Theme.animatedAccent.toString();
            const cEcho = Theme.animatedSecondary.toString();

            // Phosphor echo trail
            ctx.globalAlpha = 0.40;
            ctx.fillStyle = cEcho;
            for (let i = 0; i < n; i++) {
                const s = wave && i < wave.length ? wave[i] : 0.0;
                const x = Math.round((i / (n - 1)) * (w - pxSize));
                const y = Math.round((cy - s * amp * 0.85) / 2) * 2 + 2;
                ctx.fillRect(x, y, pxSize, pxSize);
            }

            // Stepped crisp pixel waveform trace
            ctx.globalAlpha = 1.0;
            ctx.fillStyle = cPrimary;
            let prevY = cy;
            for (let i = 0; i < n; i++) {
                const s = wave && i < wave.length ? wave[i] : 0.0;
                const x = Math.round((i / (n - 1)) * (w - pxSize));
                const y = Math.round((cy - s * amp) / 2) * 2;
                const yMin = Math.min(prevY, y);
                const yMax = Math.max(prevY, y);
                ctx.fillRect(x, yMin, pxSize, Math.max(pxSize, yMax - yMin + pxSize));
                prevY = y;
            }
        }

        function drawOrbit(ctx: var, w: int, h: int): void {
            const bars = AudioService.bars;
            const n = bars && bars.length > 0 ? bars.length : 32;
            const cx = Math.floor(w / 2);
            const cy = Math.floor(h / 2);
            const minDim = Math.min(w, h);
            const baseR = Math.max(18, Math.floor(minDim * 0.22 + AudioService.bass * 10));
            const maxLen = Math.max(16, Math.floor(minDim * 0.25));
            const block = root.compact ? 2 : 4;

            // Central pixel core pulse
            const coreR = Math.max(6, Math.floor(baseR * 0.45 + AudioService.beat * 6));
            ctx.fillStyle = Theme.animatedSecondary.toString();
            ctx.fillRect(cx - coreR, cy - coreR, coreR * 2, coreR * 2);
            ctx.fillStyle = Theme.bgPrimary.toString();
            const innerR = Math.max(3, Math.floor(coreR * 0.5));
            ctx.fillRect(cx - innerR, cy - innerR, innerR * 2, innerR * 2);

            // Radial pixel rays
            for (let i = 0; i < n; i++) {
                const val = bars && i < bars.length ? bars[i] : 0.0;
                const ang = root.orbitAngle + (i / n) * Math.PI * 2.0;
                const steps = Math.max(1, Math.round(1 + (val * maxLen) / (block + 1)));
                for (let s = 0; s < steps; s++) {
                    const r = baseR + s * (block + 2);
                    const px = Math.round((cx + Math.cos(ang) * r) / 2) * 2;
                    const py = Math.round((cy + Math.sin(ang) * r) / 2) * 2;
                    const ratio = s / Math.max(1, steps);
                    if (ratio > 0.72) ctx.fillStyle = Theme.tertiary.toString();
                    else if (ratio > 0.35) ctx.fillStyle = Theme.animatedSecondary.toString();
                    else ctx.fillStyle = Theme.animatedAccent.toString();
                    ctx.fillRect(px - block / 2, py - block / 2, block, block);
                }
            }
        }

        function drawMatrix(ctx: var, w: int, h: int): void {
            const bars = AudioService.bars;
            const n = bars && bars.length > 0 ? bars.length : 32;
            const cell = root.compact ? 4 : 6;
            const cols = Math.min(n, Math.floor(w / (cell + 2)));
            const startX = Math.floor((w - cols * (cell + 2)) / 2);

            // Base energy pillars + falling/rising matrix blocks
            for (let c = 0; c < cols; c++) {
                const val = bars && c < bars.length ? bars[c] : 0.0;
                const rows = Math.round(val * Math.floor(h / (cell + 2)));
                const x = startX + c * (cell + 2);
                for (let r = 0; r < rows; r++) {
                    const y = h - (r + 1) * (cell + 2);
                    ctx.globalAlpha = Math.max(0.25, 1.0 - (r / Math.max(1, rows)) * 0.55);
                    if (r === rows - 1) ctx.fillStyle = Theme.textPrimary.toString();
                    else if (r > rows * 0.65) ctx.fillStyle = Theme.tertiary.toString();
                    else if (r > rows * 0.3) ctx.fillStyle = Theme.animatedSecondary.toString();
                    else ctx.fillStyle = Theme.animatedAccent.toString();
                    ctx.fillRect(x, y, cell, cell);
                }
            }
            ctx.globalAlpha = 1.0;
        }

        function drawIdlePixelScene(ctx: var, w: int, h: int): void {
            const px = root.compact ? 2 : 4;
            const ph = root.idlePhase;

            // Twinkling pixel stars
            ctx.fillStyle = Theme.textMuted.toString();
            const starCount = root.compact ? 8 : 18;
            for (let i = 0; i < starCount; i++) {
                const sx = Math.floor(((i * 73 + 19) % 100) * 0.01 * (w - px));
                const sy = Math.floor(((i * 41 + 11) % 60) * 0.01 * (h - px));
                const blink = Math.sin(ph * 1.4 + i * 1.7);
                ctx.globalAlpha = blink > 0.2 ? 0.75 : 0.2;
                ctx.fillRect(Math.round(sx / px) * px, Math.round(sy / px) * px, px, px);
            }
            ctx.globalAlpha = 1.0;

            // Gentle breathing retro synthwave horizon bars
            const bars = root.compact ? 14 : 24;
            const gap = 3;
            const barW = Math.max(4, Math.floor((w - gap * (bars - 1)) / bars));
            const startX = Math.floor((w - (bars * barW + (bars - 1) * gap)) / 2);
            for (let i = 0; i < bars; i++) {
                const waveH = 0.14 + 0.10 * Math.sin(ph + i * 0.45);
                const bh = Math.max(px, Math.round((h * waveH) / px) * px);
                ctx.fillStyle = (i % 2 === 0) ? Theme.animatedAccent.toString() : Theme.animatedSecondary.toString();
                ctx.globalAlpha = 0.45;
                ctx.fillRect(startX + i * (barW + gap), h - bh - 2, barW, bh);
            }
            ctx.globalAlpha = 1.0;
        }
    }

    // Subtle pixel badge showing current visualizer mode + PipeWire status
    Row {
        visible: root.showHudLabel && !root.compact
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: 6
        spacing: 6

        Rectangle {
            width: modeTxt.implicitWidth + 10
            height: 18
            color: Qt.rgba(0, 0, 0, 0.55)
            border.width: 1
            border.color: Theme.border

            Text {
                id: modeTxt
                anchors.centerIn: parent
                text: root.activeMode.toUpperCase()
                font.family: Theme.monoFont
                font.pixelSize: 10
                color: Theme.animatedAccent
            }
        }

        Rectangle {
            width: pwTxt.implicitWidth + 10
            height: 18
            color: Qt.rgba(0, 0, 0, 0.55)
            border.width: 1
            border.color: AudioService.connected ? Theme.border : Theme.secondary

            Text {
                id: pwTxt
                anchors.centerIn: parent
                text: AudioService.connected
                    ? (AudioService.active ? "PW:LIVE" : "PW:IDLE")
                    : "PW:WAIT"
                font.family: Theme.monoFont
                font.pixelSize: 10
                color: AudioService.connected
                    ? (AudioService.active ? Theme.tertiary : Theme.textMuted)
                    : Theme.secondary
            }
        }
    }
}
