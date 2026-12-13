// Claude tarzı yıldız patlaması: merkezden çıkan, uçları yuvarlak, farklı boylarda ışınlar.
// Glyph yerine vektör çizim; rengi temadan gelir, her boyda keskin kalır.
import QtQuick

Canvas {
    id: icon
    property color color: "white"
    property real size: 14

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size
    antialiasing: true
    renderStrategy: Canvas.Cooperative

    onColorChanged: requestPaint()
    onSizeChanged: requestPaint()
    onWidthChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const w = width, h = height;
        const cx = w / 2, cy = h / 2;
        // Küçük boyda ince ışın: 16 px altında kalın çizgiler birbirine yapışıp top olur
        const lw = w < 20 ? Math.max(1.2, w * 0.09) : w * 0.12;
        const r = w / 2 - lw / 2;
        // Elle seçilmiş, hafif düzensiz ışın boyları: organik, el çizimi hissi
        const lens = [1.0, 0.76, 0.95, 0.72, 0.98, 0.82, 0.92, 0.74, 1.0, 0.8];
        const n = lens.length;
        ctx.strokeStyle = icon.color;
        ctx.lineCap = "round";
        ctx.lineWidth = lw;
        ctx.beginPath();
        for (let i = 0; i < n; i++) {
            const a = -Math.PI / 2 + i * 2 * Math.PI / n + 0.08;
            const r0 = 0;
            const r1 = r * lens[i];
            ctx.moveTo(cx + Math.cos(a) * r0, cy + Math.sin(a) * r0);
            ctx.lineTo(cx + Math.cos(a) * r1, cy + Math.sin(a) * r1);
        }
        ctx.stroke();
    }
}
