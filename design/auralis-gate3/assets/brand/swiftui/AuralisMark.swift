import SwiftUI

/// The Auralis symbol drawn natively from the approved geometry (100-unit grid).
/// Use the `AuralisSymbol` asset for static placements; use this view where the
/// mark must scale freely or animate.
struct AuralisMark: View {
    var arcColor: Color = Color("BrandInk")
    var beadColor: Color = Color("SignalCyan")

    var body: some View {
        Canvas { context, size in
            // Fit the visible bounds (63.355 × 75.5 units) into the frame.
            let unit = min(size.width / 63.355, size.height / 75.5)
            let originX = (size.width - 63.355 * unit) / 2 - 12.25 * unit
            let originY = (size.height - 75.5 * unit) / 2 - 12.25 * unit
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: originX + x * unit, y: originY + y * unit)
            }
            let centre = point(50, 50)
            let stroke = StrokeStyle(lineWidth: 7.5 * unit, lineCap: .round)

            // Outer arc: radius 34, open 100° to the right.
            var outer = Path()
            outer.addArc(center: centre, radius: 34 * unit,
                         startAngle: .degrees(50), endAngle: .degrees(310), clockwise: false)
            // Inner arc: radius 19, open 100° to the left.
            var inner = Path()
            inner.addArc(center: centre, radius: 19 * unit,
                         startAngle: .degrees(230), endAngle: .degrees(490), clockwise: false)
            context.stroke(outer, with: .color(arcColor), style: stroke)
            context.stroke(inner, with: .color(arcColor), style: stroke)

            let r = 6.2 * unit
            let bead = point(49.5, 50)
            context.fill(Path(ellipseIn: CGRect(x: bead.x - r, y: bead.y - r, width: r * 2, height: r * 2)),
                         with: .color(beadColor))
        }
        .aspectRatio(63.355 / 75.5, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Auralis")
    }
}

#Preview {
    HStack(spacing: 32) {
        AuralisMark().frame(height: 120)
        AuralisMark(arcColor: .primary, beadColor: .primary).frame(height: 29)
    }
    .padding()
}
