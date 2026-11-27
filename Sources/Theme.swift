import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

enum Theme {
    static let bg      = Color(hex: 0x0D0F13)
    static let sidebar = Color(hex: 0x111419)
    static let card    = Color(hex: 0x171A20)
    static let field   = Color(hex: 0x20242C)
    static let line    = Color.white.opacity(0.06)

    static let text    = Color(hex: 0xECEEF1)
    static let gray    = Color(hex: 0xA7ADB7)   // light gray accent
    static let dim     = Color(hex: 0x6B717C)
    static let blue    = Color(hex: 0x8CC8FF)   // light blue accent
    static let blueDim = Color(hex: 0x8CC8FF, alpha: 0.14)

    static let warn    = Color(hex: 0xF0C987)
    static let bad     = Color(hex: 0xF29C9C)

    static let radius: CGFloat = 14
}

// MARK: - Building blocks

struct Card<Content: View>: View {
    var padding: CGFloat = 20
    @ViewBuilder var content: Content
    @State private var hovering = false
    @Environment(\.uiScale) private var sc
    var body: some View {
        VStack(alignment: .leading, spacing: 14 * sc) { content }
            .padding(padding * sc)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: Theme.radius * sc).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius * sc)
                .stroke(hovering ? Theme.blue.opacity(0.18) : Theme.line))
            .animation(.easeOut(duration: 0.18).speed(Motion.speed), value: hovering)
            .onHover { hovering = $0 }
    }
}

/// Smooth spring used across the app.
extension Animation {
    static var soft: Animation { Animation.spring(response: 0.55, dampingFraction: 0.86).speed(Motion.speed) }
}

/// Global animation speed. 1 normally; slowed down only while recording the demo video
/// (MILEAGE_DEMO_SLOWMO=2.5), so a modest capture rate becomes smooth 60fps after speeding back up.
enum Motion {
    static let slowdown: Double = Double(ProcessInfo.processInfo.environment["MILEAGE_DEMO_SLOWMO"] ?? "1") ?? 1
    static let speed: Double = 1 / slowdown
}

/// A money amount that rolls its digits when it changes.
struct RollingMoney: View {
    var value: Double
    var size: CGFloat = 46
    var color: Color = Theme.text
    var body: some View {
        Text(value.money0)
            .appFont(size, .semibold, design: .rounded)
            .foregroundStyle(color)
            .monospacedDigit()
            .contentTransition(.numericText(value: value))
            .animation(.soft, value: value)
    }
}

struct ProgressRing: View {
    var progress: Double
    var lineWidth: CGFloat = 6
    var showLabel = true
    @State private var shown = 0.0
    var body: some View {
        ZStack {
            Circle().stroke(Theme.field, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, shown)))
                .stroke(Theme.blue, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if showLabel {
            Text(min(1, progress).formatted(.percent.precision(.fractionLength(0))))
                .appFont(11, .semibold, mono: true)
                .foregroundStyle(Theme.gray)
                .contentTransition(.numericText())
            }
        }
        .onAppear { withAnimation(.soft.delay(0.1)) { shown = progress } }
        .onChange(of: progress) { _, new in withAnimation(.soft) { shown = new } }
    }
}

struct Eyebrow: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .appFont(11, .semibold)
            .tracking(1.1)
            .foregroundStyle(Theme.dim)
    }
}

struct PageHeader: View {
    var title: String
    var subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).appFont(28, .semibold).foregroundStyle(Theme.text)
            Text(subtitle).appFont(13).foregroundStyle(Theme.gray)
        }
        .sPadding(.bottom, 4)
    }
}

struct Page<Content: View>: View {
    var title: String
    var subtitle: String
    @ViewBuilder var content: Content
    @Environment(\.uiScale) private var sc
    @Environment(\.compact) private var compact
    @Environment(\.wide) private var wide
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20 * sc) {
                PageHeader(title: title, subtitle: subtitle)
                content
            }
            .padding(.horizontal, (compact ? 20 : wide ? 48 : 36) * sc)
            .sPadding(.top, 40)
            .sPadding(.bottom, 36)
            .frame(maxWidth: (wide ? 1320 : 980) * sc, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.never)
    }
}

/// A small number + label.
struct Metric: View {
    var label: String
    var value: String
    var note: String? = nil
    var color: Color = Theme.text
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).appFont(12).foregroundStyle(Theme.gray)
            Text(value).appFont(22, .semibold, design: .rounded)
                .foregroundStyle(color).monospacedDigit()
                .contentTransition(.numericText())
                .animation(.soft, value: value)
            if let note { Text(note).appFont(11).foregroundStyle(Theme.dim) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ThinBar: View {
    var value: Double
    var total: Double
    var color: Color = Theme.blue
    var height: CGFloat = 6
    @State private var appeared = false
    @Environment(\.uiScale) private var sc
    var body: some View {
        let ratio = total > 0 ? value / total : (value > 0 ? 1 : 0)
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.field)
                Capsule().fill(ratio > 1 ? Theme.bad : color)
                    .frame(width: max(0, geo.size.width * min(1, appeared ? ratio : 0)))
            }
        }
        .frame(height: height * sc)
        .animation(.soft, value: ratio)
        .onAppear { withAnimation(.soft.delay(0.05)) { appeared = true } }
    }
}

/// A label on the left, anything on the right, with a hairline below.
struct LineRow<Trailing: View>: View {
    var label: String
    var detail: String? = nil
    var divider = true
    @ViewBuilder var trailing: Trailing
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).appFont(13).foregroundStyle(Theme.text)
                    if let detail { Text(detail).appFont(11).foregroundStyle(Theme.dim) }
                }
                Spacer(minLength: 12)
                trailing
            }
            .sPadding(.vertical, 9)
            if divider { Rectangle().fill(Theme.line).sFrame(height: 1) }
        }
    }
}

struct ValueText: View {
    var value: String
    var color: Color
    var body: some View {
        Text(value).appFont(13, .medium, mono: true).foregroundStyle(color)
            .contentTransition(.numericText())
            .animation(.soft, value: value)
    }
}

extension LineRow where Trailing == ValueText {
    init(label: String, value: String, detail: String? = nil, divider: Bool = true, color: Color = Theme.text) {
        self.label = label; self.detail = detail; self.divider = divider
        self.trailing = ValueText(value: value, color: color)
    }
}

struct NumberField: View {
    @Binding var value: Double
    var prefix: String? = nil
    var suffix: String? = nil
    var width: CGFloat = 110
    @Environment(\.uiScale) private var sc
    var body: some View {
        HStack(spacing: 4) {
            if let prefix { Text(prefix).foregroundStyle(Theme.dim) }
            TextField("", value: $value, format: .number.precision(.fractionLength(0...2)))
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(Theme.text)
            if let suffix { Text(suffix).foregroundStyle(Theme.dim) }
        }
        .appFont(13, mono: true)
        .sPadding(.horizontal, 10).sPadding(.vertical, 6)
        .frame(width: width * sc)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.field))
    }
}

struct PlainField: View {
    var placeholder: String
    @Binding var text: String
    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .appFont(13)
            .foregroundStyle(Theme.text)
            .sPadding(.horizontal, 10).sPadding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.field))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .appFont(13, .semibold)
            .foregroundStyle(Theme.bg)
            .sPadding(.horizontal, 14).sPadding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.blue.opacity(configuration.isPressed ? 0.75 : 1)))
            .contentShape(Rectangle())
    }
}

struct SubtleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .appFont(12, .medium)
            .foregroundStyle(Theme.gray)
            .sPadding(.horizontal, 12).sPadding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.field.opacity(configuration.isPressed ? 0.6 : 1)))
            .contentShape(Rectangle())
    }
}

/// Pill-style segmented control.
struct Segmented<T: Hashable>: View {
    var options: [(T, String)]
    @Binding var selection: T
    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { opt in
                Button { selection = opt.0 } label: {
                    Text(opt.1)
                        .appFont(12, .medium)
                        .foregroundStyle(selection == opt.0 ? Theme.text : Theme.dim)
                        .sPadding(.horizontal, 12).sPadding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 6).fill(selection == opt.0 ? Theme.field : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .sPadding(3)
        .background(RoundedRectangle(cornerRadius: 9).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.line))
    }
}

struct IconButton: View {
    var systemName: String
    var help: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: systemName).appFont(11, .medium).foregroundStyle(Theme.dim)
                .sFrame(width: 22, height: 22).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
