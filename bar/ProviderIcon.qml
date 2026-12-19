// Yapay zekâ sağlayıcıları için vektör simgeler (Claude, Codex, Copilot, Antigravity).
// Glyph yerine Canvas çizimi; renk temadan gelir, 14-16 px boyda keskin kalır.
import QtQuick

Canvas {
    id: icon
    property string provider: "claude"
    property color color: "white"
    property real size: 14

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size
    antialiasing: true
    renderStrategy: Canvas.Cooperative

    onProviderChanged: requestPaint()
    onColorChanged: requestPaint()
    onSizeChanged: requestPaint()
    onWidthChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const w = width, h = height;
        const cx = w / 2, cy = h / 2;
        ctx.strokeStyle = icon.color;
        ctx.fillStyle = icon.color;

        if (icon.provider === "claude") {
            // 10 ışınlı yıldız patlaması (eski ClaudeIcon)
            const lw = w < 20 ? Math.max(1.2, w * 0.09) : w * 0.12;
            const r = w / 2 - lw / 2;
            const lens = [1.0, 0.76, 0.95, 0.72, 0.98, 0.82, 0.92, 0.74, 1.0, 0.8];
            const n = lens.length;
            ctx.lineCap = "round";
            ctx.lineWidth = lw;
            ctx.beginPath();
            for (let i = 0; i < n; i++) {
                const a = -Math.PI / 2 + i * 2 * Math.PI / n + 0.08;
                const r1 = r * lens[i];
                ctx.moveTo(cx, cy);
                ctx.lineTo(cx + Math.cos(a) * r1, cy + Math.sin(a) * r1);
            }
            ctx.stroke();
        } else if (icon.provider === "codex") {
            // OpenAI altıgen düğüm: merkezin etrafında 6 teğet halka/yaprak
            const lw = Math.max(1.15, w * 0.095);
            const rOuter = w * 0.23;
            const dist = w * 0.21;
            ctx.lineWidth = lw;
            ctx.lineCap = "round";
            for (let i = 0; i < 6; i++) {
                const a = -Math.PI / 2 + i * Math.PI / 3;
                const px = cx + Math.cos(a) * dist;
                const py = cy + Math.sin(a) * dist;
                ctx.beginPath();
                ctx.arc(px, py, rOuter, a - Math.PI * 0.62, a + Math.PI * 0.62);
                ctx.stroke();
            }
            // Merkez altıgen bağ
            ctx.beginPath();
            const rIn = w * 0.14;
            for (let i = 0; i < 6; i++) {
                const a = -Math.PI / 2 + i * Math.PI / 3;
                const x = cx + Math.cos(a) * rIn;
                const y = cy + Math.sin(a) * rIn;
                if (i === 0) ctx.moveTo(x, y);
                else ctx.lineTo(x, y);
            }
            ctx.closePath();
            ctx.stroke();
        } else if (icon.provider === "copilot") {
            // Copilot vizörü: yuvarlatılmış başlık + iki lens göz
            const lw = Math.max(1.2, w * 0.095);
            ctx.lineWidth = lw;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";

            const vw = w * 0.84;
            const vh = h * 0.56;
            const vx = cx - vw / 2;
            const vy = cy - vh / 2 + h * 0.06;
            const rr = vh * 0.36;

            // Üst köprü yay (başlık tepesi)
            ctx.beginPath();
            ctx.arc(cx, vy + h * 0.04, vw * 0.34, Math.PI * 1.12, Math.PI * 1.88);
            ctx.stroke();

            // Vizör çerçevesi
            ctx.beginPath();
            ctx.moveTo(vx + rr, vy);
            ctx.lineTo(vx + vw - rr, vy);
            ctx.quadraticCurveTo(vx + vw, vy, vx + vw, vy + rr);
            ctx.lineTo(vx + vw, vy + vh - rr);
            ctx.quadraticCurveTo(vx + vw, vy + vh, vx + vw - rr, vy + vh);
            ctx.lineTo(vx + rr, vy + vh);
            ctx.quadraticCurveTo(vx, vy + vh, vx, vy + vh - rr);
            ctx.lineTo(vx, vy + rr);
            ctx.quadraticCurveTo(vx, vy, vx + rr, vy);
            ctx.closePath();
            ctx.stroke();

            // İki dikey lens çizgisi
            const eyeDx = vw * 0.19;
            const eyeH = vh * 0.42;
            const eyeY0 = vy + (vh - eyeH) / 2;
            ctx.lineWidth = Math.max(1.4, w * 0.12);
            ctx.beginPath();
            ctx.moveTo(cx - eyeDx, eyeY0);
            ctx.lineTo(cx - eyeDx, eyeY0 + eyeH);
            ctx.moveTo(cx + eyeDx, eyeY0);
            ctx.lineTo(cx + eyeDx, eyeY0 + eyeH);
            ctx.stroke();
        } else if (icon.provider === "antigravity") {
            // Antigravity / Gemini: içbükey 4 köşeli yıldız (sparkle)
            const r = w * 0.47;
            const k = w * 0.11; // içbükey kontrol noktası açıklığı
            ctx.beginPath();
            ctx.moveTo(cx, cy - r);
            ctx.quadraticCurveTo(cx + k, cy - k, cx + r, cy);
            ctx.quadraticCurveTo(cx + k, cy + k, cx, cy + r);
            ctx.quadraticCurveTo(cx - k, cy + k, cx - r, cy);
            ctx.quadraticCurveTo(cx - k, cy - k, cx, cy - r);
            ctx.closePath();
            ctx.fill();
        } else {
            // Genel yedek simge: merkezde nokta + halka
            const lw = Math.max(1.2, w * 0.1);
            ctx.lineWidth = lw;
            ctx.beginPath();
            ctx.arc(cx, cy, w * 0.38, 0, Math.PI * 2);
            ctx.stroke();
            ctx.beginPath();
            ctx.arc(cx, cy, w * 0.12, 0, Math.PI * 2);
            ctx.fill();
        }
    }
}
