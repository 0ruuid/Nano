import SwiftUI

// MARK: - Page

/// One Settings page: a glass stage header, then its sections.
struct SettingsPage<Content: View>: View {
    var title: String
    var subtitle: String?
    /// A link on its own line under the subtitle.
    var link: (title: String, url: URL)?
    var trailing: AnyView?
    /// Colours glowing inside the header card. A Bit passes its own.
    var glow: [Color]
    /// The page's state as the stage's art: a Bit's live view, or a summary.
    var art: AnyView?
    /// Short facts under the art.
    var facts: [SettingsStageFact]
    /// A plain title with no stage, for pages whose content is already visual.
    var plainHeader: Bool
    @ViewBuilder let content: Content

    init(
        title: LocalizedStringResource = "",
        subtitle: LocalizedStringResource? = nil,
        link: (title: String, url: URL)? = nil,
        trailing: AnyView? = nil,
        glow: [Color] = SettingsStageGlow.neutral,
        art: AnyView? = nil,
        facts: [SettingsStageFact] = [],
        plainHeader: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.title = String(localized: title)
        self.subtitle = subtitle.map { String(localized: $0) }
        self.link = link
        self.trailing = trailing
        self.glow = glow
        self.art = art
        self.facts = facts
        self.plainHeader = plainHeader
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if !title.isEmpty || art != nil {
                if plainHeader {
                    heading(titleSize: 22)
                } else {
                    SettingsStage(glow: glow) {
                        VStack(alignment: .leading, spacing: 14) {
                            // A page whose art carries its own title skips the heading.
                            if !title.isEmpty { heading(titleSize: 20) }
                            if let art { art }
                            if !facts.isEmpty { SettingsStageFacts(facts: facts) }
                        }
                    }
                }
            }
            content
            Spacer(minLength: 0)
        }
    }

    private func heading(titleSize: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: titleSize, weight: .semibold))
                    .accessibilityIdentifier("settings.page.title")
                    .testProbe("settings.page.title.\(title)")
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let link {
                    Link(link.title, destination: link.url)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .underline()
                        .padding(.top, 3)
                }
            }
            Spacer(minLength: 12)
            if let trailing {
                trailing
            }
        }
    }
}

struct SettingsStageFact: Hashable {
    /// Read first, in the primary colour, as in "4" of "4 tracked".
    var value: String?
    var label: String
    var isWarning = false

    init(value: String? = nil, label: LocalizedStringResource, isWarning: Bool = false) {
        self.init(value: value, verbatim: String(localized: label), isWarning: isWarning)
    }

    init(value: String? = nil, verbatim label: String, isWarning: Bool = false) {
        self.value = value
        self.label = label
        self.isWarning = isWarning
    }
}

/// Each page's colours, glowing inside its header card. They stay inside
/// the card's border: no colour spills onto the page.
enum SettingsStageGlow {
    static let neutral: [Color] = [
        Color(red: 0.24, green: 0.33, blue: 0.56),
        Color(red: 0.31, green: 0.49, blue: 1.0),
        Color(red: 0.63, green: 0.40, blue: 1.0),
    ]
    static let notifications: [Color] = [
        Color(red: 0.24, green: 0.33, blue: 0.56),
        Color(red: 1, green: 0.42, blue: 0.36),
        Color(red: 0.63, green: 0.40, blue: 1.0),
    ]
    static func bit(_ module: NanoModuleID) -> [Color] {
        switch module {
        case .agents: [Color(red: 1, green: 0.45, blue: 0.3), Color(red: 0.55, green: 0.35, blue: 0.95), Color(red: 1, green: 0.6, blue: 0.2)]
        case .voiceDictation: [Color(red: 0.2, green: 0.45, blue: 1), Color(red: 0.15, green: 0.75, blue: 0.7), Color(red: 0.3, green: 0.8, blue: 0.45)]
        case .cue: [Color(red: 1, green: 0.7, blue: 0.2), Color(red: 0.7, green: 0.42, blue: 0.2), Color(red: 0.95, green: 0.45, blue: 0.4)]
        case .mixer: [Color(red: 0.2, green: 0.75, blue: 0.5), Color(red: 0.25, green: 0.45, blue: 0.95), Color(red: 0.2, green: 0.7, blue: 0.75)]
        case .snap: [Color(red: 0.4, green: 0.45, blue: 1), Color(red: 0.6, green: 0.35, blue: 0.95), Color(red: 0.3, green: 0.6, blue: 1)]
        case .storage, .systemMonitor: [Color(red: 0.3, green: 0.55, blue: 1), Color(red: 0.2, green: 0.75, blue: 0.7), Color(red: 0.6, green: 0.4, blue: 1)]
        default: neutral
        }
    }
    static let privacy: [Color] = [
        Color(red: 0.18, green: 0.75, blue: 0.44),
        Color(red: 0.31, green: 0.49, blue: 1.0),
        Color(red: 0.63, green: 0.40, blue: 1.0),
    ]
    static let support: [Color] = [
        Color(red: 1, green: 0.37, blue: 0.36),
        Color(red: 1, green: 0.69, blue: 0.18),
        Color(red: 1, green: 0.42, blue: 0.6),
    ]
    static let permissions: [Color] = [
        Color(red: 0.04, green: 0.52, blue: 1),
        Color(red: 0.18, green: 0.83, blue: 0.79),
        Color(red: 1, green: 0.69, blue: 0.18),
    ]
}

/// Soft blurred ellipses of a page's colours. Always drawn inside a clipped
/// card, never behind one.
struct SettingsGlow: View {
    let colors: [Color]

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let count = max(colors.count, 1)
            ZStack {
                ForEach(Array(colors.enumerated()), id: \.offset) { index, color in
                    Ellipse()
                        .fill(color)
                        .frame(width: size.width * 0.5, height: size.height * 1.2)
                        .position(
                            x: size.width * (CGFloat(index) + 0.5) / CGFloat(count),
                            y: size.height * (index.isMultiple(of: 2) ? 0.35 : 0.65)
                        )
                }
            }
            .blur(radius: 30)
        }
        .accessibilityHidden(true)
    }
}

struct SettingsStageFacts: View {
    let facts: [SettingsStageFact]

    var body: some View {
        HStack(spacing: 14) {
            ForEach(facts, id: \.self) { fact in
                (fact.value.map { Text($0 + " ").foregroundStyle(.primary).fontWeight(.medium) } ?? Text(""))
                    + Text(fact.label).foregroundStyle(fact.isWarning ? AnyShapeStyle(SettingsChrome.warning) : AnyShapeStyle(.secondary))
            }
        }
        .font(.system(size: 11.5))
        .monospacedDigit()
        .lineLimit(1)
    }
}

/// A frosted panel at the top of a page, its colours glowing inside it.
struct SettingsStage<Content: View>: View {
    var glow: [Color]
    @ViewBuilder let content: Content
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let dark = colorScheme == .dark
        content
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    shape.fill(reduceTransparency ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor)) : AnyShapeStyle(.ultraThinMaterial))
                    if !reduceTransparency {
                        SettingsGlow(colors: glow).opacity(dark ? 0.45 : 0.4)
                    }
                    shape.fill(dark ? Color(white: 0.16).opacity(0.45) : Color.white.opacity(0.45))
                    shape.strokeBorder(Color.primary.opacity(dark ? 0.14 : 0.08), lineWidth: 0.8)
                }
                .clipShape(shape)
                .shadow(color: .black.opacity(dark ? 0.25 : 0.08), radius: 10, y: 4)
            }
    }
}

/// A chip in a status stage: a feature to switch, or a permission's state.
/// An amber chip with a dot needs something before it works.
struct SettingsStageChip: View {
    var title: String?
    var symbol: String
    var isOn = true
    var needsAttention = false
    var help: String?
    var action: (() -> Void)?

    var body: some View {
        if let action {
            Button(action: action) { ChipFace(chip: self, interactive: true) }
                .buttonStyle(.plain)
                .help(help ?? title ?? "")
        } else {
            ChipFace(chip: self, interactive: false).help(help ?? title ?? "")
        }
    }
}

private struct ChipFace: View {
    let chip: SettingsStageChip
    let interactive: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        let dark = colorScheme == .dark
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        let ink: Color = chip.needsAttention ? SettingsChrome.warning : .primary
        let fill: Color = chip.needsAttention
            ? SettingsChrome.warningFill.opacity(0.2)
            : Color.primary.opacity((chip.isOn ? 0.08 : 0.03) + (hovering && isEnabled ? 0.05 : 0))
        HStack(spacing: 6) {
            Image(systemName: chip.symbol)
                .font(.system(size: 12.5, weight: .medium))
                .frame(width: 15)
            if let title = chip.title {
                Text(title).font(.system(size: 11.5, weight: .medium))
            }
        }
        // Off stays readable: an off feature is a choice, not a disabled control.
        .foregroundStyle(ink.opacity(chip.isOn ? 0.88 : 0.55))
        .padding(.leading, chip.title == nil ? 0 : 9)
        .padding(.trailing, chip.title == nil ? 0 : (chip.needsAttention ? 14 : 9))
        .frame(minWidth: 30, minHeight: 30)
        .background(fill, in: shape)
        .overlay {
            shape.strokeBorder(
                chip.needsAttention ? SettingsChrome.warningFill.opacity(0.55) : Color.primary.opacity(dark ? 0.12 : 0.1),
                lineWidth: 0.5
            )
        }
        // The dot says "needs something" without leaning on colour alone.
        .overlay(alignment: .topTrailing) {
            if chip.needsAttention {
                Circle().fill(SettingsChrome.warningFill).frame(width: 6, height: 6).padding(3)
            }
        }
        .opacity(isEnabled ? 1 : 0.45)
        .contentShape(shape)
        .onHover { hovering = interactive && $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovering)
    }
}

/// The inner pane of a stage that holds a Bit's live view.
struct SettingsStageWell<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        content
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.05), in: shape)
            .overlay { shape.strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.5) }
    }
}

/// A Bit's on and off switch, for the right side of its page header.
struct SettingsModuleSwitch: View {
    let module: NanoModuleID
    @ObservedObject var settings: NanoSettings

    var body: some View {
        Toggle(module.title, isOn: Binding(
            get: { settings.isEnabled(module) },
            set: { on in withAnimation(.easeOut(duration: 0.16)) { settings.setEnabled(on, for: module) } }
        ))
        .labelsHidden()
        .toggleStyle(HeroSwitchToggleStyle(showsLabel: false))
        .help(settings.isEnabled(module) ? "Turn \(module.title) off" : "Turn \(module.title) on")
    }
}

/// An agent's brand logo, 18 pt on a 26 pt tile. Marks drawn only in white
/// sit on a dark tile in light mode, or they disappear.
struct AgentLogoTile: View {
    let provider: AgentProviderID
    var size: CGFloat = 26
    @Environment(\.colorScheme) private var colorScheme

    private static let whiteOnly: Set<String> = ["cline", "clinepass", "goose", "grok", "kilo", "kimi", "opencode", "opencodego", "pi"]

    var body: some View {
        let dark = colorScheme == .light && Self.whiteOnly.contains(provider.rawValue)
        AgentBrandMark(provider: provider, size: size * 0.69)
            .frame(width: size, height: size)
            .background(
                dark ? AnyShapeStyle(Color.black.opacity(0.82)) : AnyShapeStyle(Color.primary.opacity(0.08)),
                in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            )
            .accessibilityHidden(true)
    }
}

/// A tag in a live view, such as "Waiting for you".
struct SettingsStageTag: View {
    let text: String
    var tint: Color = .secondary

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .frame(height: 18)
            .background(tint.opacity(0.16), in: Capsule())
            .lineLimit(1)
            .fixedSize()
    }
}

// MARK: - Sections and rows

/// A titled group of rows in one rounded box, with hairlines between rows.
struct SettingsSection<Content: View>: View {
    var title: String?
    var trailing: String?
    var footer: String?
    @ViewBuilder let content: Content

    init(
        _ title: LocalizedStringResource? = nil,
        trailing: LocalizedStringResource? = nil,
        footer: LocalizedStringResource? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title.map { String(localized: $0) }
        self.trailing = trailing.map { String(localized: $0) }
        self.footer = footer.map { String(localized: $0) }
        self.content = content()
    }

    init(
        verbatim title: String?,
        trailing: String? = nil,
        footer: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.trailing = trailing
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if title != nil || trailing != nil {
                HStack(alignment: .firstTextBaseline) {
                    if let title {
                        Text(title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    if let trailing {
                        Text(trailing)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 2)
            }
            _VariadicView.Tree(SettingsRowStack()) {
                content
            }
            .settingsGroupBackground()
            if let footer {
                Text(footer)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 2)
            }
        }
    }
}

private struct SettingsRowStack: _VariadicView_MultiViewRoot {
    @ViewBuilder
    func body(children: _VariadicView.Children) -> some View {
        let lastID = children.last?.id
        VStack(spacing: 0) {
            ForEach(Array(children.enumerated()), id: \.element.id) { index, child in
                child
                if child.id != lastID {
                    // The hairline starts where the next row's text starts, so it
                    // clears that row's icon tile. Divider snaps to whole pixels;
                    // a 0.5pt rectangle vanished on every other row at 1x.
                    Divider()
                        .opacity(0.55)
                        .padding(.leading, children[index + 1][SettingsRowTextInset.self])
                }
            }
        }
    }
}

/// Where a row's text starts, read by the hairline above it.
struct SettingsRowTextInset: _ViewTraitKey {
    static let defaultValue: CGFloat = SettingsRowMetrics.horizontalPadding
}

enum SettingsRowMetrics {
    static let horizontalPadding: CGFloat = 14
    static let iconSize: CGFloat = 26
    static let iconSpacing: CGFloat = 11
    static let minHeight: CGFloat = 50
    /// Help text stops here so it never runs under the trailing control.
    static let subtitleMaxWidth: CGFloat = 470
    static var textInsetWithIcon: CGFloat { horizontalPadding + iconSize + iconSpacing }
    static let leadingWidth: CGFloat = 12
}

struct SettingsGroupBackground: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        let dark = colorScheme == .dark
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            // White boxes on light glass; a faint lift on dark glass.
            .background(shape.fill(dark ? Color.white.opacity(0.055) : Color.white.opacity(0.5)))
            .overlay { shape.strokeBorder(dark ? Color.white.opacity(0.1) : Color.black.opacity(0.08), lineWidth: 0.5) }
    }
}

extension View {
    func settingsGroupBackground() -> some View {
        modifier(SettingsGroupBackground())
    }
}

/// A row: optional icon tile, a title with one line of help, and a trailing control.
struct SettingsRow<Trailing: View>: View {
    var symbol: String?
    let title: String
    var subtitle: String?
    var subtitleIsWarning = false
    /// Drawn before the icon in a fixed slot, such as a drag handle.
    var leading: AnyView?
    @ViewBuilder let trailing: Trailing

    init(
        _ title: LocalizedStringResource,
        symbol: String? = nil,
        subtitle: LocalizedStringResource? = nil,
        subtitleIsWarning: Bool = false,
        leading: AnyView? = nil,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.init(
            verbatim: String(localized: title),
            symbol: symbol,
            subtitle: subtitle.map { String(localized: $0) },
            subtitleIsWarning: subtitleIsWarning,
            leading: leading,
            trailing: trailing
        )
    }

    init(
        verbatim title: String,
        symbol: String? = nil,
        subtitle: String? = nil,
        subtitleIsWarning: Bool = false,
        leading: AnyView? = nil,
        @ViewBuilder trailing: () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.symbol = symbol
        self.subtitle = subtitle
        self.subtitleIsWarning = subtitleIsWarning
        self.leading = leading
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: SettingsRowMetrics.iconSpacing) {
            if let leading {
                leading.frame(width: SettingsRowMetrics.leadingWidth)
            }
            if let symbol {
                SettingsIconTile(symbol: symbol, size: SettingsRowMetrics.iconSize)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(subtitleIsWarning ? AnyShapeStyle(SettingsChrome.warning) : AnyShapeStyle(.secondary))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: SettingsRowMetrics.subtitleMaxWidth, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, SettingsRowMetrics.horizontalPadding)
        .padding(.vertical, 9)
        .frame(minHeight: SettingsRowMetrics.minHeight)
        .contentShape(Rectangle())
        ._trait(
            SettingsRowTextInset.self,
            (symbol == nil ? SettingsRowMetrics.horizontalPadding : SettingsRowMetrics.textInsetWithIcon)
                + (leading == nil ? 0 : SettingsRowMetrics.leadingWidth + SettingsRowMetrics.iconSpacing)
        )
    }
}

/// A row whose trailing control is a switch.
struct SettingsToggleRow: View {
    let title: String
    var symbol: String?
    var subtitle: String?
    var subtitleIsWarning = false
    @Binding var isOn: Bool

    init(
        _ title: LocalizedStringResource,
        symbol: String? = nil,
        subtitle: LocalizedStringResource? = nil,
        subtitleIsWarning: Bool = false,
        isOn: Binding<Bool>
    ) {
        self.init(
            verbatim: String(localized: title),
            symbol: symbol,
            subtitle: subtitle.map { String(localized: $0) },
            subtitleIsWarning: subtitleIsWarning,
            isOn: isOn
        )
    }

    init(
        verbatim title: String,
        symbol: String? = nil,
        subtitle: String? = nil,
        subtitleIsWarning: Bool = false,
        isOn: Binding<Bool>
    ) {
        self.title = title
        self.symbol = symbol
        self.subtitle = subtitle
        self.subtitleIsWarning = subtitleIsWarning
        _isOn = isOn
    }

    var body: some View {
        SettingsRow(verbatim: title, symbol: symbol, subtitle: subtitle, subtitleIsWarning: subtitleIsWarning) {
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .toggleStyle(HeroSwitchToggleStyle(showsLabel: false))
        }
        // One element that reads as a switch named after its row. Combining
        // the children left the switch itself without a name or a value.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? String(localized: "On") : String(localized: "Off"))
        .accessibilityHint(subtitle ?? "")
        .accessibilityAddTraits(.isToggle)
        .accessibilityAction { isOn.toggle() }
    }
}

struct SettingsIconTile: View {
    let symbol: String
    var size: CGFloat = 24

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.52, weight: .medium))
            .frame(width: size, height: size)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Attention strip at the top of a page, for something that blocks features.
struct SettingsBanner: View {
    let title: LocalizedStringResource
    let detail: LocalizedStringResource
    let action: LocalizedStringResource
    let perform: () -> Void

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 17))
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: perform) { Text(action) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.orange.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.3), lineWidth: 0.5)
        }
    }
}

/// A small on/off capsule, for choices that sit side by side in one row.
struct SettingsChipToggle: View {
    let title: String
    @Binding var isOn: Bool
    var isEnabled = true

    init(title: LocalizedStringResource, isOn: Binding<Bool>, isEnabled: Bool = true) {
        self.title = String(localized: title)
        _isOn = isOn
        self.isEnabled = isEnabled
    }

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            // Colour alone shows the state, so a chip is the same width on or off
            // and each column stays aligned.
            // Fill only: a hairline border broke up along the pill's edge at
            // some positions, so it looked cut off.
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .padding(.horizontal, 9)
                .frame(height: 22)
                .foregroundStyle(isOn ? SettingsChrome.accent : Color.secondary)
                .background(
                    isOn ? SettingsChrome.accent.opacity(0.2) : Color.primary.opacity(0.07),
                    in: Capsule()
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? String(localized: "On") : String(localized: "Off"))
        .accessibilityAddTraits(.isToggle)
    }
}

// MARK: - Cards (free-form content)

/// Free-form grouped box for content that isn't a list of rows.
struct SettingsCard<Content: View>: View {
    var spacing: CGFloat = 14
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            content
        }
        .padding(14)
        .settingsGroupBackground()
    }
}

struct SettingsGroupTitle: View {
    let title: String
    let detail: String

    init(title: LocalizedStringResource, detail: LocalizedStringResource = "") {
        self.title = String(localized: title)
        self.detail = String(localized: detail)
    }

    init<S: StringProtocol>(title: LocalizedStringResource, detail: S) {
        self.title = String(localized: title)
        self.detail = String(detail)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            if !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Notification pill previews

/// What each notification source puts on the island, drawn small enough to sit
/// in its row. A static stand-in: swap `content` for an animated capture later
/// without touching the rows.
struct NotificationPreviewPill: View {
    let source: IslandNotificationSource
    var isOn = true

    var body: some View {
        HStack(spacing: 6) {
            content
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.white)
        .padding(.leading, 8)
        .padding(.trailing, 10)
        .frame(height: 24)
        .background(Color.black, in: Capsule())
        .overlay { Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5) }
        .opacity(isOn ? 1 : 0.45)
        .fixedSize()
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        switch source {
        case .volume:
            Image(systemName: "speaker.wave.2.fill")
            meter(0.6)
        case .brightness:
            Image(systemName: "sun.max.fill")
            meter(0.8)
        case .bluetooth:
            Image(systemName: "airpodspro")
            Text("AirPods Pro")
            Text("84%").foregroundStyle(.white.opacity(0.55))
        case .battery:
            Image(systemName: "bolt.fill")
            Text("Charging")
            Text("41%").foregroundStyle(.white.opacity(0.55))
        case .timer:
            Image(systemName: "timer")
            Text("Focus done")
        case .agent:
            Image(systemName: "terminal.fill")
            Text("Claude finished")
        case .system:
            Image(systemName: "message.fill")
            Text("Maya: dinner at 8?")
        }
    }

    private func meter(_ value: Double) -> some View {
        Capsule()
            .fill(Color.white.opacity(0.2))
            .frame(width: 44, height: 4)
            .overlay(alignment: .leading) {
                Capsule().fill(Color.white).frame(width: 44 * value, height: 4)
            }
    }
}

// MARK: - Search

/// One searchable setting: where it lives and the row to scroll to.
struct SettingsSearchItem: Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
    let destination: SettingsDestination
    /// Row to scroll to and highlight; nil opens the page only.
    var anchor: String?

    init(_ title: String, _ detail: String, _ destination: SettingsDestination, anchor: String? = nil) {
        self.title = title
        self.detail = detail
        self.destination = destination
        self.anchor = anchor
        id = "\(destination.rawValue):\(anchor ?? title)"
    }

    static func localized(
        _ title: LocalizedStringResource,
        _ detail: LocalizedStringResource,
        _ destination: SettingsDestination,
        anchor: String? = nil
    ) -> SettingsSearchItem {
        SettingsSearchItem(String(localized: title), String(localized: detail), destination, anchor: anchor)
    }

    @MainActor
    static func index(settings: NanoSettings) -> [SettingsSearchItem] {
        var items: [SettingsSearchItem] = [
            .localized("Interface language", "System follows the macOS language.", .general, anchor: "language.interface"),
            .localized("Require a click to open", "Hovering opens the island; a click keeps it open", .general, anchor: "open.click"),
            .localized("Follow the active display", "Move the island to the display you're using", .general, anchor: "open.display"),
            .localized("Hide in full screen", "Hide the island while a video or app is full screen", .general, anchor: "open.fullScreen"),
            .localized("Automatically hide the island", "Hide the island while nothing is happening", .general, anchor: "open.autoHide"),
            .localized("Open at login", "Start Nano when you log in", .general, anchor: "open.login"),
            .localized("Show in the menu bar", "The Nano icon in the menu bar", .general, anchor: "open.menuBar"),
            .localized("Quit Nano", "Stop the island until you open Nano again", .general, anchor: "app.quit"),
            .localized("Check for updates", "Update checks and the latest version", .privacy, anchor: "updates.check"),
            .localized("Report a bug", "Send feedback or request a feature on GitHub", .privacy, anchor: "feedback.bug"),
            .localized("Replay setup", "Walk through features and Bits again", .general, anchor: "setup.replay"),
            .localized("Shape", "Notch or Floating", .island, anchor: "island.shape"),
            .localized("Surface", "Solid Black, Liquid Glass, or Hybrid", .island, anchor: "island.surface"),
            .localized("Surface color", "The island's base color", .island, anchor: "island.surfaceColor"),
            .localized("Glass tint", "Colors the glass and the lower edge of Hybrid", .island, anchor: "island.tint"),
            .localized("Lower gradient tint", "Colors the lower edge of Hybrid", .island, anchor: "island.tint"),
            .localized("Surface opacity", "Lower lets more of the wallpaper through", .island, anchor: "island.opacity"),
            .localized("Glass intensity", "How strongly the glass blurs what's behind it", .island, anchor: "island.glass"),
            .localized("Gradient midpoint", "Where Hybrid's black gives way to glass", .island, anchor: "island.midpoint"),
            .localized("Reset appearance", "Back to the default surface", .island, anchor: "island.reset"),
            .localized("Size", "Regular or Mini, which keeps the icons and drops the words", .island, anchor: "island.size"),
            .localized("Width", "How wide the closed island is", .island, anchor: "island.width"),
            .localized("Distance from top", "How far a floating island sits below the top edge", .island, anchor: "island.topOffset"),
            .localized("Fit inside the menu bar", "Mini floats inside the menu bar on a display without a notch", .island, anchor: "island.fitsMenuBar"),
            .localized("Reset size and position", "Back to the default width and gap", .island, anchor: "island.resetSize"),
            .localized("Dashboard layout", "Drag features into slots, widgets, sizes", .dashboard, anchor: "dashboard.editor"),
            .localized("Restore default dashboard", "Put the original layout back", .dashboard),
            .localized("Buttons under the island", "Choose and order the buttons under the open island", .dashboard, anchor: "dashboard.buttons"),
            .localized("Outline cards that need you", "Agent approvals and questions, a moving outline in the agent's color", .notifications, anchor: "notif.agentOutline"),
            .localized("Replace the macOS HUD", "Media keys, volume and brightness keys go to Nano", .notifications, anchor: "notif.mediaKeys"),
            .localized("Notification access", "Full Disk Access lets Nano read macOS notifications", .notifications, anchor: "notif.system.access"),
            .localized("Show message text", "The body of each macOS notification", .notifications, anchor: "notif.system.body"),
            .localized("Show app buttons", "Complete, Archive, Snooze on the card", .notifications, anchor: "notif.system.actions"),
            .localized("Hide previews while the camera is on", "Only the app name during calls", .notifications, anchor: "notif.system.camera"),
            .localized("Catch up after sleep or lock", "One card for what arrived while you were away", .notifications, anchor: "notif.system.catchUp"),
            .localized("Handle notifications with Nano", "Close the matching macOS banner", .notifications, anchor: "notif.system.banners"),
            .localized("Who's calling", "FaceTime and iPhone calls on the island", .notifications, anchor: "notif.system.calls"),
            .localized("Reply from the island", "Answer iMessages inside the card", .notifications, anchor: "notif.system.reply"),
            .localized("Sender photos", "Contact photos on iMessage cards", .notifications, anchor: "notif.system.photos"),
            .localized("Mark read after replying", "Clears the Messages unread badge", .notifications, anchor: "notif.system.markRead"),
            .localized("Mute an app", "Keep an app's notifications off the island", .notifications, anchor: "notif.system.mute"),
            .localized("Show quota as", "Used or remaining", .agents, anchor: "agents.quota"),
            .localized("Live hooks", "Connect agents for approvals and questions", .agents, anchor: "agents.hooks"),
            .localized("Codex approvals", "Answer them in Nano or leave them to Codex", .agents, anchor: "agents.codexApprovals"),
            .localized("Hold to allow risky commands", "Press and hold Allow for commands that can destroy work", .agents, anchor: "agents.holdToAllow"),
            .localized("Open sessions in cmux", "Jump to the exact cmux tab running a session", .agents, anchor: "agents.cmux"),
            .localized("Agent sounds", "A sound when an agent needs approval or asks a question", .agents, anchor: "agents.alerts.sounds"),
            .localized("Usage alerts", "A card when a usage limit passes a level", .agents, anchor: "agents.alerts.usage"),
            .localized("Claude usage", "Local status data for the 5h and 7d windows", .agents, anchor: "agents.claudeUsage"),
            .localized("Sessions and usage", "Which agents Nano tracks", .agents, anchor: "agents.providers"),
            .localized("Quill insights", "Speed, time saved, words, streak", .voiceDictation),
            .localized("Quill shortcut", "Hold to talk, release to paste", .voiceDictation),
            .localized("Quill engine", "Parakeet, Cohere or Whisper, on this Mac", .voiceDictation),
            .localized("Dictionary", "Words and snippets for dictation", .voiceDictation),
            .localized("Cue folders", "Projects and stash folders", .cue),
            .localized("Cue capture shortcut", "A keyboard shortcut from any app", .cue),
            .localized("Open Mixer", "Give every app its own volume", .mixer),
            .localized("Mute microphone shortcut", "Mute the microphone from any app", .mixer),
            .localized("Audio access", "Lets the Mixer change each app's volume", .mixer),
            .localized("Open Storage", "Measure the disk and see what could go to the Trash", .storage),
            .localized("Low space alert", "Suggest a cleanup when free space runs low", .storage),
            .localized("Cleanup agent", "Clean up disk space and trash old folders with an agent", .storage),
            .localized("Version", "About Nano", .privacy, anchor: "privacy.about"),
            .localized("Donate", "Tip on Ko-fi, optional", .support, anchor: "support.tip"),
            .localized("More apps", "Quill for Windows and Screenie", .support, anchor: "support.projects"),
        ]
        for module in [NanoModuleID.music, .calendar, .weather, .timer, .camera, .tray] {
            items.append(.init(module.title, module.featureDescription, .general, anchor: "feature.\(module.rawValue)"))
        }
        // Rows that are not on screen with the current settings have nothing
        // to scroll to. Surface rows follow the chosen surface.
        items.removeAll { item in
            switch item.anchor ?? "" {
            case "island.tint":
                // One row with two names. Keep the name the surface shows.
                return settings.appearance == .solidBlack
                    || (item.title == String(localized: "Lower gradient tint")) != (settings.appearance == .hybrid)
            case "island.glass":
                return settings.appearance == .solidBlack
            case "island.midpoint":
                return settings.appearance != .hybrid
            case "island.topOffset":
                return settings.placement != .floating
            case "island.fitsMenuBar":
                return settings.placement != .floating || !settings.islandGeometry.isMini
            case let anchor where anchor.hasPrefix("notif.system."):
                return !settings.isNotificationSourceAvailable(.system)
            default:
                return false
            }
        }
        for bit in NanoBit.all {
            items.append(.init(bit.module.title, String(localized: "Bit: \(bit.module.featureDescription)"), .bits, anchor: "bit.\(bit.module.rawValue)"))
        }
        items.append(.init("Request a Bit", "Suggest an open-source project for Nano", .bits, anchor: "bits.request"))
        for source in IslandNotificationSource.allCases where settings.isNotificationSourceAvailable(source) {
            // The macOS source is already called Notifications, and "Agents
            // notifications" is not how anyone says it.
            let title: String
            switch source {
            case .system: title = source.title
            case .agent: title = String(localized: "Agent notifications")
            default: title = String(localized: "\(source.title) notifications")
            }
            items.append(.init(title, source.subtitle, .notifications, anchor: "notif.\(source.rawValue)"))
        }
        for kind in NanoPermissionKind.allCases {
            items.append(.init(String(localized: "\(kind.title) permission"), kind.detail, .permissions, anchor: "perm.\(kind.rawValue)"))
        }
        let available = SettingsDestination.available(settings: settings)
        return items.filter { available.contains($0.destination) }
    }

    /// Title matches first, then help-text matches.
    @MainActor
    static func search(_ query: String, settings: NanoSettings) -> [SettingsSearchItem] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return [] }
        let all = index(settings: settings)
        // Titles that start with the query, then titles with a word that
        // does, then any other title match. Order within each tier is kept.
        func rank(_ title: String) -> Int {
            let lower = title.lowercased()
            if lower.hasPrefix(needle) { return 0 }
            if lower.split(separator: " ").contains(where: { $0.hasPrefix(needle) }) { return 1 }
            return 2
        }
        let byTitle = all.enumerated()
            .filter { $0.element.title.lowercased().contains(needle) }
            .sorted { (rank($0.element.title), $0.offset) < (rank($1.element.title), $1.offset) }
            .map(\.element)
        let byDetail = all.filter { !$0.title.lowercased().contains(needle) && $0.detail.lowercased().contains(needle) }
        var seen = Set<String>()
        return (byTitle + byDetail).filter { seen.insert($0.id).inserted }.prefix(12).map { $0 }
    }
}

private struct SettingsHighlightKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    /// The row a search result pointed at, highlighted for a moment.
    var settingsHighlight: String? {
        get { self[SettingsHighlightKey.self] }
        set { self[SettingsHighlightKey.self] = newValue }
    }
}

private struct SettingsAnchor: ViewModifier {
    let id: String
    @Environment(\.settingsHighlight) private var highlight

    func body(content: Content) -> some View {
        content
            .id(id)
            .overlay {
                if highlight == id {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(SettingsChrome.accent.opacity(0.1))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(SettingsChrome.accent, lineWidth: 2)
                        }
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.25), value: highlight == id)
    }
}

extension View {
    /// Lets search scroll to this view and highlight it.
    func settingsAnchor(_ id: String) -> some View {
        modifier(SettingsAnchor(id: id))
    }
}

// MARK: - Test probe

/// Where tagged controls sit, by stable ID, so window-level tests can drive
/// them with real mouse events without hard-coded coordinates. Debug builds
/// only; release builds compile the modifier away.
@MainActor
enum NanoTestProbe {
    /// Frames in the hosting view's coordinate space (top-left origin).
    static var frames: [String: CGRect] = [:]
}

extension View {
    @ViewBuilder
    func testProbe(_ id: String) -> some View {
        #if DEBUG
        background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { NanoTestProbe.frames[id] = proxy.frame(in: .global) }
                    .onChange(of: proxy.frame(in: .global)) { _, frame in NanoTestProbe.frames[id] = frame }
            }
        }
        #else
        self
        #endif
    }
}
