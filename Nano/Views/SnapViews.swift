import AppKit
import SwiftUI

/// The island while a window is dragged to it: a row of layouts, each zone a
/// drop target. A window drag sends no hover events, so the panel hit-tests
/// the pointer against the tile frames this view reports.
struct SnapModuleView: View {
    @ObservedObject var snap: WindowSnapController

    static let tile = CGSize(width: 66, height: 44)
    static let tileSpacing: CGFloat = 8
    static let caption: CGFloat = 14
    static let captionGap: CGFloat = 10
    /// The island around it: 15pt module padding on every side.
    static var size: CGSize {
        let count = CGFloat(SnapLayout.all.count)
        return CGSize(
            width: count * tile.width + (count - 1) * tileSpacing + 30 + 40,
            height: tile.height + captionGap + caption + 30
        )
    }

    var body: some View {
        VStack(spacing: Self.captionGap) {
            HStack(spacing: Self.tileSpacing) {
                ForEach(SnapLayout.all) { layout in
                    SnapLayoutTile(layout: layout, hovered: snap.hovered?.layout == layout.id ? snap.hovered?.zone : nil)
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(key: SnapTileFrames.self, value: [layout.id: proxy.frame(in: .global)])
                            }
                        }
                }
            }
            HStack {
                Text(snap.hovered?.snapZone?.name ?? "Drop on a zone to place the window")
                    .foregroundStyle(.white.opacity(snap.hovered == nil ? 0.45 : 0.9))
                    .contentTransition(.opacity)
                Spacer(minLength: 0)
                Text("Esc cancels")
                    .foregroundStyle(.white.opacity(0.35))
            }
            .font(.system(size: 11, weight: .medium))
            .frame(height: Self.caption)
            .padding(.horizontal, 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onPreferenceChange(SnapTileFrames.self) { frames in
            MainActor.assumeIsolated { snap.tileFrames = frames }
        }
        .animation(.easeOut(duration: 0.12), value: snap.hovered)
    }
}

private struct SnapTileFrames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

/// One layout, drawn as its zones inside a small screen.
struct SnapLayoutTile: View {
    let layout: SnapLayout
    var hovered: Int?

    private static let inset: CGFloat = 4
    private static let gap: CGFloat = 3

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        GeometryReader { proxy in
            let area = proxy.size
            let inner = CGRect(x: Self.inset, y: Self.inset, width: area.width - Self.inset * 2, height: area.height - Self.inset * 2)
            ForEach(Array(layout.zones.enumerated()), id: \.offset) { index, zone in
                let rect = CGRect(
                    x: inner.minX + zone.rect.minX * inner.width,
                    y: inner.minY + zone.rect.minY * inner.height,
                    width: zone.rect.width * inner.width,
                    height: zone.rect.height * inner.height
                ).insetBy(dx: Self.gap / 2, dy: Self.gap / 2)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(index == hovered ? Color(red: 0.43, green: 0.49, blue: 1) : .white.opacity(0.16))
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
            }
        }
        .frame(width: SnapModuleView.tile.width, height: SnapModuleView.tile.height)
        .background(.white.opacity(hovered == nil ? 0.05 : 0.1), in: shape)
        .overlay { shape.strokeBorder(.white.opacity(hovered == nil ? 0.08 : 0.25), lineWidth: 0.5) }
        .accessibilityHidden(true)
    }
}

struct SnapSettingsPane: View {
    @ObservedObject var settings: NanoSettings
    @State private var macOSFillsOnTopEdge = SnapSettingsPane.readTopEdgeTiling()
    @State private var accessibilityTrusted = AXIsProcessTrusted()

    var body: some View {
        SettingsPage(
            title: "Snap",
            subtitle: "Drag a window to the island and drop it on a layout to place it. Hover a zone to see where it lands.",
            link: NanoBit.all.first { $0.module == .snap }?.source?.credit,
            trailing: AnyView(SettingsModuleSwitch(module: .snap, settings: settings)),
            glow: SettingsStageGlow.bit(.snap),
            art: AnyView(SettingsStageWell {
                HStack(spacing: 8) {
                    ForEach(SnapLayout.all) { layout in
                        SnapLayoutTile(layout: layout)
                            .environment(\.colorScheme, .dark)
                            .background(.black, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("\(SnapLayout.all.count) layouts")
            }),
            facts: [
                SettingsStageFact(value: "\(SnapLayout.all.count)", label: "layouts"),
                SettingsStageFact(label: "Esc cancels a drag"),
            ] + (accessibilityTrusted ? [SettingsStageFact(label: "Uses Accessibility")] : [])
        ) {
            if !accessibilityTrusted {
                SettingsSection {
                    SettingsRow(
                        "Snap needs Accessibility",
                        symbol: "exclamationmark.triangle",
                        subtitle: "Without it, dragging a window doesn't open the layouts.",
                        subtitleIsWarning: true
                    ) {
                        Button("Grant") {
                            NotificationCenter.default.post(name: .nanoOpenSettings, object: SettingsDestination.permissions.rawValue)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
            }
            if macOSFillsOnTopEdge {
                SettingsSection("macOS tiling") {
                    SettingsRow(
                        "macOS fills the screen at the top edge",
                        symbol: "exclamationmark.triangle",
                        subtitle: "A window dragged past the island to the menu bar fills the screen instead. Turn off \"Drag windows to menu bar to fill screen\" in Desktop & Dock."
                    ) {
                        Button("Open Desktop & Dock") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension")!)
                        }
                        .controlSize(.small)
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            macOSFillsOnTopEdge = Self.readTopEdgeTiling()
            accessibilityTrusted = AXIsProcessTrusted()
        }
    }

    /// macOS 15's "Drag windows to menu bar to fill screen", on unless turned off.
    private static func readTopEdgeTiling() -> Bool {
        guard #available(macOS 15, *) else { return false }
        return UserDefaults(suiteName: "com.apple.WindowManager")?.object(forKey: "EnableTopTilingByEdgeDrag") as? Bool ?? true
    }
}
