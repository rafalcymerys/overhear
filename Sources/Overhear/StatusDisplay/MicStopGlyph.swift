import SwiftUI

/// The glyph on the bubble's button: a microphone, saying dictation is on,
/// that turns into a stop square when the pointer comes onto it — what a
/// click will do, shown only once a click is on the way. The microphone's
/// body shrinks into the square while its cradle and stand draw themselves
/// away.
///
/// Drawn in a space of `design` points and scaled to the size it is given, so
/// the proportions hold at any size.
struct MicStopGlyph: View {
    let isStop: Bool
    let size: CGFloat
    let color: Color

    private static let design: CGFloat = 80

    var body: some View {
        ZStack {
            // The stand eases rather than springs, so it never bounces back
            // into view.
            MicBase()
                .trim(from: 0, to: isStop ? 0 : 1)
                .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .frame(width: 44, height: 56)
                .offset(y: 6)
                .opacity(isStop ? 0 : 1)
                .animation(.easeOut(duration: 0.25), value: isStop)

            MicCradle()
                .trim(from: 0, to: isStop ? 0 : 1)
                .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .frame(width: 44, height: 56)
                .offset(y: 6)
                .opacity(isStop ? 0 : 1)

            RoundedRectangle(cornerRadius: isStop ? 9 : 14, style: .continuous)
                .fill(color)
                .frame(width: isStop ? 36 : 28, height: isStop ? 36 : 44)
                .offset(y: isStop ? 0 : -8)
        }
        .frame(width: Self.design, height: Self.design)
        .animation(.spring(response: 0.45, dampingFraction: 0.7), value: isStop)
        .scaleEffect(size / Self.design)
        .frame(width: size, height: size)
    }
}

/// The U-shaped cradle under the microphone's body.
private struct MicCradle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addArc(center: CGPoint(x: rect.midX, y: rect.minY + 20), radius: rect.width / 2,
                    startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
        return path
    }
}

/// The stem and base the microphone stands on.
private struct MicBase: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = rect.width / 2
        let bottom = rect.maxY - 2
        path.move(to: CGPoint(x: rect.midX, y: rect.minY + 20 + radius))
        path.addLine(to: CGPoint(x: rect.midX, y: bottom))
        path.move(to: CGPoint(x: rect.midX - 10, y: bottom))
        path.addLine(to: CGPoint(x: rect.midX + 10, y: bottom))
        return path
    }
}
