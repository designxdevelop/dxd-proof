import SwiftUI

/// A stack of paper proofs, with a single hand-drawn correction.
struct ProofIllustration: View {
    var body: some View {
        Canvas { canvas, size in
            let factor = size.width / 360
            canvas.scaleBy(x: factor, y: factor)
            for i in 0..<3 {
                var page = canvas
                page.translateBy(x: 180 + CGFloat(i - 1) * 59, y: i == 1 ? 102 : 115)
                page.rotate(by: .degrees([-13, 2, 14][i]))
                let card = Path(roundedRect: CGRect(x: -59, y: -82, width: 118, height: 164), cornerRadius: 6)
                page.fill(card, with: .color(Color(white: [0.2, 0.32, 0.95][i])))
                page.stroke(card, with: .color(.black.opacity(0.6)), lineWidth: 1.4)
                let ink = i == 2 ? Color.black : .white
                for (row, w) in [32, 83, 59, 94, 94, 70].enumerated() {
                    let bar = CGRect(x: -46, y: [-68, -50, -38, 32, 42, 52][row], width: CGFloat(w),
                                     height: row == 1 || row == 2 ? 8 : 4)
                    page.fill(Path(bar), with: .color(ink.opacity(row <= 2 ? 0.92 : 0.4)))
                }
                page.fill(Path(CGRect(x: -46, y: -18, width: 92, height: 40)), with: .color(ink.opacity(0.15)))
            }
            var pen = Path()
            pen.move(to: CGPoint(x: 298, y: 83))
            pen.addCurve(to: CGPoint(x: 192, y: 100), control1: CGPoint(x: 215, y: 32), control2: CGPoint(x: 139, y: 74))
            pen.addCurve(to: CGPoint(x: 289, y: 80), control1: CGPoint(x: 245, y: 129), control2: CGPoint(x: 334, y: 114))
            pen.addQuadCurve(to: CGPoint(x: 233, y: 62), control: CGPoint(x: 266, y: 63))
            canvas.stroke(pen, with: .color(.orangeInk), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        }.accessibilityHidden(true)
    }
}
