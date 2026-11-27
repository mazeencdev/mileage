// Renders the app icon and a brand preview from the same LogoMark used in the app.
// Built by tools/make_icon.sh together with Theme/Scale/Logo/Models sources.
import SwiftUI
import AppKit

@MainActor func png(_ view: some View, size: CGSize, to path: String) {
    let r = ImageRenderer(content: view.frame(width: size.width, height: size.height))
    r.scale = 1
    guard let cg = r.cgImage else { print("render failed", path); return }
    let rep = NSBitmapImageRep(cgImage: cg)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

@MainActor func run() {
    let out = CommandLine.arguments[1]
    let iconset = out + "/AppIcon.iconset"
    try? FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)
    let sizes: [(Int, String)] = [(16,"16x16"),(32,"16x16@2x"),(32,"32x32"),(64,"32x32@2x"),(128,"128x128"),(256,"128x128@2x"),
                                  (256,"256x256"),(512,"256x256@2x"),(512,"512x512"),(1024,"512x512@2x")]
    for (px, name) in sizes {
        let s = CGFloat(px)
        // macOS icon grid: artwork is ~80% of the canvas with room for the shadow.
        let icon = ZStack {
            LogoMark(size: s * 0.805, detailed: px >= 128)
                .shadow(color: .black.opacity(0.35), radius: s * 0.02, y: s * 0.012)
        }
        png(icon, size: CGSize(width: s, height: s), to: "\(iconset)/icon_\(name).png")
    }
    let brand = VStack(spacing: 26) {
        LogoMark(size: 240, detailed: true)
        VStack(spacing: 8) {
            Text(Brand.name).font(.system(size: 64, weight: .semibold, design: .rounded)).foregroundStyle(Theme.text)
            Text(Brand.tagline).font(.system(size: 22)).foregroundStyle(Theme.blue)
        }
        HStack(spacing: 40) {
            LogoMark(size: 64)
            Wordmark(markSize: 40, textSize: 30)
            LogoMark(size: 32)
        }
        .padding(.top, 10)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Theme.bg)
    png(brand, size: CGSize(width: 1000, height: 720), to: out + "/brand-preview.png")
}

MainActor.assumeIsolated { run() }
