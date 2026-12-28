import AppKit
import SwiftUI

enum AppTheme: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: Self { self }

    var symbol: String {
        switch self {
        case .system: return "display"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }

    var title: String {
        switch self {
        case .system: return L10n.t("跟随系统", "System")
        case .light: return L10n.t("浅色", "Light")
        case .dark: return L10n.t("深色", "Dark")
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

// Animate the lens itself so a change of NSAppearance cannot restart the transition.
private struct DaylightLens: View, Animatable {
    nonisolated var phase: Double
    nonisolated var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    var body: some View {
        let t = min(1, max(0, phase))
        let eclipse = pow(sin(.pi * t), 3)
        let gold = Color(red: 1, green: 0.83, blue: 0.53)
        ZStack {
            if #available(macOS 26.0, *) {
                Capsule().fill(.clear).glassEffect(.regular, in: Capsule())
            } else {
                Capsule().fill(.ultraThinMaterial)
            }
            Capsule().fill(LinearGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.07)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing))
            Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.95), .gray.opacity(0.32), .white.opacity(0.65)],
                                                    startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            Image(systemName: "sun.max.fill").rotationEffect(.degrees(90 * t))
                .opacity(max(0, 1 - 2 * t))
            Circle().fill(Color.black.opacity(eclipse)).frame(width: 12, height: 12)
                .overlay(Circle().stroke(gold.opacity(eclipse), lineWidth: 1))
                .shadow(color: gold.opacity(eclipse), radius: 4)
            Image(systemName: "moon.fill").rotationEffect(.degrees(-35 * (1 - t)))
                .opacity(max(0, 2 * t - 1))
        }
        .font(.system(size: 14, weight: .medium))
        .frame(width: 44, height: 30)
        .shadow(color: .black.opacity(0.20), radius: 3, y: 1)
        .offset(x: 44 * t)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct ThemeSegmentedPicker: View {
    @Binding var selection: AppTheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorScheme) private var scheme
    @MainActor private final class Motion: ObservableObject { @Published var phase: Double? }
    @StateObject private var motion = Motion()
    @GestureState private var isDragging = false
    private var drag: Double? { isDragging ? motion.phase : nil }
    private var position: Double { selection == .dark || (selection == .system && scheme == .dark) ? 1 : 0 }

    private func select(_ theme: AppTheme) {
        motion.phase = nil
        selection = theme
    }

    private func option(_ theme: AppTheme) -> some View {
        Button { select(theme) } label: {
            Image(systemName: theme.symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(selection == theme ? Color.primary : Color.secondary)
                .opacity(theme != .system && (drag != nil || (selection != .system && selection == theme)) ? 0 : 1)
                .frame(width: theme == .system ? 34 : 44, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(theme.title).accessibilityLabel(theme.title)
        .accessibilityAddTraits(selection == theme ? .isSelected : [])
    }

    var body: some View {
        HStack(spacing: 8) {
            option(.system)
                .background(selection == .system ? Color.accentColor.opacity(0.16) : .clear, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12)))
            ZStack(alignment: .leading) {
                HStack(spacing: 0) { option(.light); option(.dark) }
                DaylightLens(phase: drag ?? position)
                    .opacity(selection == .system && drag == nil ? 0 : 1)
            }
            .padding(3)
            .background(.thinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.7))
            .contentShape(Capsule())
            .highPriorityGesture(DragGesture(minimumDistance: 4)
                .updating($isDragging) { _, state, _ in state = true }
                .onChanged { motion.phase = min(1, max(0, ($0.location.x - 25) / 44)) }
                .onEnded { value in
                    let theme: AppTheme = value.location.x < 47 ? .light : .dark
                    motion.phase = nil
                    select(theme)
                })
        }
        .onChange(of: isDragging) { active in
            if !active { motion.phase = nil }
        }
        .onDisappear { motion.phase = nil }
        .animation(reduce || drag != nil ? nil : .timingCurve(0.3, 0.04, 0.18, 1, duration: 0.62), value: drag ?? position)
        .animation(reduce ? nil : .easeInOut(duration: 0.2), value: selection == .system)
    }
}

private final class ModalWindow: NSWindow {
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, event.locationInWindow.y > frame.height - 44 {
            performDrag(with: event)
            return
        }
        super.sendEvent(event)
    }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class AboutModalController: NSObject, NSWindowDelegate {
    static let shared = AboutModalController()

    private var changelogWindow: NSWindow?
    private var sponsorWindow: NSWindow?

    func updateAppearance(_ theme: AppTheme) {
        changelogWindow?.appearance = theme.nsAppearance
        sponsorWindow?.appearance = theme.nsAppearance
    }

    func showChangelog(theme: AppTheme) {
        if let existing = changelogWindow {
            existing.appearance = theme.nsAppearance
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }
        let window = makeModalWindow(
            size: NSSize(width: 472, height: 476),
            appearance: theme.nsAppearance
        )
        window.contentView = NSHostingView(
            rootView: ChangelogModalView { [weak self] in
                self?.changelogWindow?.close()
            }
        )
        window.contentView?.wantsLayer = true
        window.contentView?.layer?.cornerRadius = 20
        window.contentView?.layer?.cornerCurve = .continuous
        window.contentView?.layer?.masksToBounds = true
        changelogWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

    func showSponsor(theme: AppTheme) {
        if let existing = sponsorWindow {
            existing.appearance = theme.nsAppearance
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }
        let window = makeModalWindow(
            size: NSSize(width: 468, height: 344),
            appearance: theme.nsAppearance
        )
        window.contentView = NSHostingView(
            rootView: SponsorModalView { [weak self] in
                self?.sponsorWindow?.close()
            }
        )
        window.contentView?.wantsLayer = true
        window.contentView?.layer?.cornerRadius = 20
        window.contentView?.layer?.cornerCurve = .continuous
        window.contentView?.layer?.masksToBounds = true
        sponsorWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeModalWindow(size: NSSize, appearance: NSAppearance?) -> NSWindow {
        let window = ModalWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.delegate = self
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isMovable = true
        window.isMovableByWindowBackground = true
        window.appearance = appearance
        window.level = .floating
        window.isReleasedWhenClosed = false
        return window
    }

    func windowWillClose(_ notification: Notification) {
        guard let closed = notification.object as? NSWindow else { return }
        if closed === changelogWindow {
            changelogWindow = nil
        } else if closed === sponsorWindow {
            sponsorWindow = nil
        }
    }
}

private struct ModalGlassButton: View {
    let title: String
    var prominent = false
    var tint: Color? = nil
    var isCancel = false
    let action: () -> Void

    var body: some View {
        let label = Text(title)
            .font(.system(size: 13, weight: prominent ? .semibold : .medium))
            .lineLimit(1)
            .padding(.horizontal, prominent ? 10 : 8)
            .padding(.vertical, 3.5)

        styledButton(label: label)
    }

    @ViewBuilder
    private func styledButton<Label: View>(label: Label) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                applyCancel(
                    Button(action: action) { label }
                        .buttonStyle(.glassProminent)
                        .buttonBorderShape(.capsule)
                        .tint(tint)
                )
            } else {
                applyCancel(
                    Button(action: action) { label }
                        .buttonStyle(.glass)
                        .buttonBorderShape(.capsule)
                )
            }
        } else if #available(macOS 14.0, *) {
            if prominent {
                applyCancel(
                    Button(action: action) { label }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .tint(tint)
                )
            } else {
                applyCancel(
                    Button(action: action) { label }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                )
            }
        } else {
            if prominent {
                applyCancel(
                    Button(action: action) { label }
                        .buttonStyle(.borderedProminent)
                        .clipShape(Capsule())
                        .tint(tint)
                )
            } else {
                applyCancel(
                    Button(action: action) { label }
                        .buttonStyle(.bordered)
                        .clipShape(Capsule())
                )
            }
        }
    }

    @ViewBuilder
    private func applyCancel<V: View>(_ view: V) -> some View {
        if isCancel {
            view.keyboardShortcut(.cancelAction)
        } else {
            view
        }
    }
}

private struct ModalSoftScrollContainer<Header: View, Content: View, Footer: View>: View {
    @ViewBuilder let header: () -> Header
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footer: () -> Footer

    var body: some View {
        if #available(macOS 26.0, *) {
            ScrollView {
                content()
            }
            .scrollEdgeEffectStyle(.soft, for: .vertical)
            .safeAreaBar(edge: .top, spacing: 0) {
                header()
            }
            .safeAreaBar(edge: .bottom, spacing: 0) {
                footer()
            }
        } else {
            ScrollView {
                content()
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                header()
                    .background(.ultraThinMaterial)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                footer()
                    .background(.ultraThinMaterial)
            }
        }
    }
}

private struct ChangelogModalView: View {
    let onClose: () -> Void
    @ObservedObject private var l10n = L10n.shared

    private static let fullChangelogURL = URL(string: "https://github.com/W-H-Chen/Skylight/blob/main/CHANGELOG.md")!
    private static let changelogOrange = Color(red: 0.94, green: 0.48, blue: 0.12)

    var body: some View {
        let _ = l10n.language
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        ModalSoftScrollContainer {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(L10n.t("近期更新", "What's New"))
                    .font(.system(size: 17, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 12)
            .overlay(WindowGrip())
        } content: {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(ChangelogRelease.all) { release in
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(alignment: .center) {
                            Text(release.version)
                                .font(.system(size: 14.5, weight: .semibold))
                                .monospacedDigit()
                            Text(release.date)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary.opacity(0.8))
                                .monospacedDigit()
                            Spacer()
                            if release.localBuild {
                                Text(L10n.t("本地构建", "Local build"))
                                    .font(.caption).foregroundStyle(.secondary)
                            } else {
                                Button {
                                    NSWorkspace.shared.open(release.releaseURL)
                                } label: {
                                    HStack(spacing: 3) {
                                        Text(L10n.t("详情", "Details"))
                                        Image(systemName: "arrow.up.right.square")
                                            .font(.system(size: 11))
                                    }
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help(release.releaseURL.absoluteString)
                            }
                        }

                        VStack(alignment: .leading, spacing: 7) {
                            ForEach(release.items) { item in
                                HStack(alignment: .top, spacing: 8) {
                                    Text(item.tag.title)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                        .fixedSize()
                                    Text(item.text)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.primary.opacity(0.92))
                                        .fixedSize(horizontal: false, vertical: true)
                                        .padding(.top, 1)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 6)
        } footer: {
            HStack(spacing: 10) {
                Spacer()
                ModalGlassButton(
                    title: L10n.t("查看完整更新内容", "Full Changelog"),
                    prominent: false
                ) {
                    NSWorkspace.shared.open(Self.fullChangelogURL)
                }
                ModalGlassButton(
                    title: L10n.t("知道了", "Got It"),
                    prominent: true,
                    tint: Self.changelogOrange,
                    isCancel: true,
                    action: onClose
                )
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 16)
        }
        .frame(width: 472, height: 476)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.92), in: shape)
        .background(PanelBackdrop())
        .overlay { WindowEdges(top: 20, bottom: 16) }
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
        )
    }
}

private struct SponsorModalView: View {
    let onClose: () -> Void
    @ObservedObject private var l10n = L10n.shared

    @MainActor private static var qrCache: [String: NSImage] = [:]

    private func loadQRImage(_ resource: String) -> NSImage? {
        if let cached = Self.qrCache[resource] {
            return cached
        }
        if let url = Bundle.main.url(forResource: resource, withExtension: "jpg"),
           let image = NSImage(contentsOf: url) {
            Self.qrCache[resource] = image
            return image
        }
        return nil
    }

    var body: some View {
        let _ = l10n.language
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        ModalSoftScrollContainer {
            HStack(spacing: 8) {
                Image(systemName: "hand.thumbsup.fill")
                    .font(.system(size: 15))
                    .foregroundStyle(Color(red: 0.95, green: 0.62, blue: 0.12))
                Text(L10n.t("鼓励一下", "Support"))
                    .font(.system(size: 17, weight: .semibold))
                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 8)
            .overlay(WindowGrip())
        } content: {
            VStack(alignment: .leading, spacing: 14) {
                Text(L10n.t(
                    "目前支持支付宝、微信，可支付任意金额，谢谢您的支持！",
                    "Alipay and WeChat Pay are supported for any amount. Thank you for your support!"
                ))
                .font(.system(size: 12.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 18) {
                    qrCard(
                        resource: "Sponsor-Alipay",
                        title: L10n.t("支付宝", "Alipay"),
                        accent: Color(red: 0.09, green: 0.47, blue: 1.0)
                    )
                    qrCard(
                        resource: "Sponsor-WeChat",
                        title: L10n.t("微信支付", "WeChat Pay"),
                        accent: Color(red: 0.03, green: 0.76, blue: 0.38)
                    )
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 2)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 4)
        } footer: {
            HStack {
                Spacer()
                ModalGlassButton(
                    title: L10n.t("知道了", "Close"),
                    prominent: true,
                    tint: .accentColor,
                    isCancel: true,
                    action: onClose
                )
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .frame(width: 468, height: 344)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.92), in: shape)
        .background(PanelBackdrop())
        .overlay { WindowEdges(top: 20, bottom: 16) }
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
        )
    }

    private func qrCard(resource: String, title: String, accent: Color) -> some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
                if let image = loadQRImage(resource) {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .padding(8)
                } else {
                    Image(systemName: "qrcode")
                        .font(.system(size: 48))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 176, height: 176)

            HStack(spacing: 5) {
                Circle()
                    .fill(accent)
                    .frame(width: 7, height: 7)
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
            }
        }
        .frame(maxWidth: .infinity)
    }
}
