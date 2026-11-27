import SwiftUI

enum Brand {
    static let name = "Mileage"
    static let tagline = "Every dollar, further."
}

/// The Mileage mark: a dashboard gauge that doubles as a budget meter.
/// A light-blue arc fills two-thirds of the dial, with a needle pointing into the "good" zone.
struct LogoMark: View {
    var size: CGFloat
    /// Adds tick marks and a soft glow — for the app icon and large displays.
    var detailed = false
    var progress: Double = 0.66

    var body: some View {
        let corner = size * 0.27
        let dial = size * 0.58
        let line = size * (detailed ? 0.072 : 0.09)
        let sweep = 240.0 / 360.0
        let needleAngle = 240 * progress - 120      // degrees from straight up
        let drop = size * 0.045                       // dial sits a touch low, like a gauge

        ZStack {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x252D3B), Color(hex: 0x10141B)],
                                     startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.16), Color.white.opacity(0.03)],
                                             startPoint: .top, endPoint: .bottom),
                              lineWidth: max(0.6, size * 0.012))

            ZStack {
                if detailed {
                    Circle()
                        .fill(RadialGradient(colors: [Theme.blue.opacity(0.18), .clear],
                                             center: .center, startRadius: 0, endRadius: dial * 0.6))
                        .frame(width: dial * 1.3, height: dial * 1.3)
                    ForEach(0..<9) { i in
                        let a = 240.0 * Double(i) / 8 - 120
                        Capsule()
                            .fill(Theme.gray.opacity(i % 2 == 0 ? 0.55 : 0.3))
                            .frame(width: size * 0.012, height: size * (i % 2 == 0 ? 0.04 : 0.025))
                            .offset(y: -dial * 0.5 - line * 1.35)
                            .rotationEffect(.degrees(a))
                    }
                }
                Group {
                    Circle()
                        .trim(from: 0, to: sweep)
                        .stroke(Theme.gray.opacity(0.22), style: StrokeStyle(lineWidth: line, lineCap: .round))
                    Circle()
                        .trim(from: 0, to: sweep * progress)
                        .stroke(LinearGradient(colors: [Theme.blue.opacity(0.65), Theme.blue],
                                               startPoint: .bottomLeading, endPoint: .topTrailing),
                                style: StrokeStyle(lineWidth: line, lineCap: .round))
                }
                .rotationEffect(.degrees(150))   // open at the bottom, like a speedometer
                .frame(width: dial, height: dial)

                Capsule()
                    .fill(Theme.text)
                    .frame(width: size * 0.05, height: dial * 0.46)
                    .offset(y: -dial * 0.23)
                    .rotationEffect(.degrees(needleAngle))
                Circle().fill(Theme.text).frame(width: size * 0.11, height: size * 0.11)
                Circle().fill(Color(hex: 0x10141B)).frame(width: size * 0.04, height: size * 0.04)
            }
            .offset(y: drop)
        }
        .frame(width: size, height: size)
    }
}

/// Logo + name, used in the sidebar and welcome screen.
struct Wordmark: View {
    var markSize: CGFloat = 22
    var textSize: CGFloat = 15
    var body: some View {
        HStack(spacing: textSize * 0.55) {
            LogoMark(size: markSize)
            Text(Brand.name)
                .font(.system(size: textSize, weight: .semibold, design: .rounded))
                .tracking(0.2)
                .foregroundStyle(Theme.text)
        }
    }
}
