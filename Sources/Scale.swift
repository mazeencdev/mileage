import SwiftUI

// Responsive sizing: the main window works out a scale factor from its size
// (1.0 at normal and large sizes — never enlarged — down to 0.85 when small),
// whether to use stacked "compact" layouts, and whether there's room for "wide" multi-column layouts. Every font, padding and fixed size reads it.

private struct UIScaleKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
private struct CompactKey: EnvironmentKey { static let defaultValue = false }
private struct WideKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var uiScale: CGFloat {
        get { self[UIScaleKey.self] }
        set { self[UIScaleKey.self] = newValue }
    }
    /// True when the content area is narrow and side-by-side layouts should stack.
    var compact: Bool {
        get { self[CompactKey.self] }
        set { self[CompactKey.self] = newValue }
    }
    /// True when there's room for extra columns (large windows and fullscreen).
    var wide: Bool {
        get { self[WideKey.self] }
        set { self[WideKey.self] = newValue }
    }
}

enum Layout {
    static let baseSize = CGSize(width: 1040, height: 720)
    static let minScale: CGFloat = 0.85
    static let maxScale: CGFloat = 1.0
    /// Below this window width the sidebar shows icons only.
    static let collapseSidebarBelow: CGFloat = 820
    /// Content narrower than this (in design points) stacks side-by-side sections.
    static let compactBelow: CGFloat = 760
    /// Content at least this wide (fullscreen / big windows) gets extra columns.
    static let wideFrom: CGFloat = 1200

    static func scale(for size: CGSize) -> CGFloat {
        let raw = min(size.width / baseSize.width, size.height / baseSize.height)
        let clamped = min(maxScale, max(minScale, raw))
        return (clamped * 50).rounded() / 50   // 0.02 steps keeps resizing smooth but cheap
    }
}

private struct AppFont: ViewModifier {
    @Environment(\.uiScale) private var s
    var size: CGFloat
    var weight: Font.Weight
    var design: Font.Design
    var mono: Bool
    func body(content: Content) -> some View {
        let f = Font.system(size: size * s, weight: weight, design: design)
        return content.font(mono ? f.monospacedDigit() : f)
    }
}

private struct ScaledFrame: ViewModifier {
    @Environment(\.uiScale) private var s
    var width: CGFloat?
    var height: CGFloat?
    var alignment: Alignment
    func body(content: Content) -> some View {
        content.frame(width: width.map { $0 * s }, height: height.map { $0 * s }, alignment: alignment)
    }
}

private struct ScaledPadding: ViewModifier {
    @Environment(\.uiScale) private var s
    var edges: Edge.Set
    var length: CGFloat
    func body(content: Content) -> some View { content.padding(edges, length * s) }
}

extension View {
    func appFont(_ size: CGFloat, _ weight: Font.Weight = .regular, design: Font.Design = .default, mono: Bool = false) -> some View {
        modifier(AppFont(size: size, weight: weight, design: design, mono: mono))
    }
    func sFrame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View {
        modifier(ScaledFrame(width: width, height: height, alignment: alignment))
    }
    func sPadding(_ length: CGFloat) -> some View { modifier(ScaledPadding(edges: .all, length: length)) }
    func sPadding(_ edges: Edge.Set, _ length: CGFloat) -> some View { modifier(ScaledPadding(edges: edges, length: length)) }
}

/// Side by side normally; stacked when the window is narrow.
struct AdaptiveStack<Content: View>: View {
    var spacing: CGFloat = 14
    @ViewBuilder var content: Content
    @Environment(\.compact) private var compact
    @Environment(\.uiScale) private var s
    var body: some View {
        if compact {
            VStack(alignment: .leading, spacing: spacing * s) { content }
        } else {
            HStack(alignment: .top, spacing: spacing * s) { content }
        }
    }
}
