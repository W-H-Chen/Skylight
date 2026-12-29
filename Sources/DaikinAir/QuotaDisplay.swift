import SwiftUI

struct QuotaDisplayPreferences: Codable, Equatable {
    var showAll = true
    var dynamicAll = false
    var compact = false

    func dynamicColumns(for count: Int) -> Int {
        compact && dynamicAll && count > 1 ? 2 : 1
    }
}

extension QuotaDisplayPreferences {
    private enum LegacyKey: String, CodingKey { case applyToNotch }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        showAll = try values.decode(Bool.self, forKey: .showAll)
        compact = try values.decode(Bool.self, forKey: .compact)
        if let value = try values.decodeIfPresent(Bool.self, forKey: .dynamicAll) {
            dynamicAll = value
        } else {
            // Preserve the mode actually visible before the two controls were split.
            let old = try decoder.container(keyedBy: LegacyKey.self).decode(Bool.self, forKey: .applyToNotch)
            dynamicAll = showAll && old
        }
    }
}

extension QuotaMonitor {
    var notchRows: Int {
        guard displayPreferences.dynamicAll else { return 1 }
        let count = targets.count
        let columns = displayPreferences.dynamicColumns(for: count)
        return max(1, (count + columns - 1) / columns)
    }

    var availableProviders: [QuotaProvider] {
        let active = Set(targets.map(\.provider))
        return QuotaProvider.allCases.filter(active.contains)
    }

    func selectedProvider(notch: Bool) -> QuotaProvider {
        let preferred = notch ? notchProvider : dashboardProvider
        let available = availableProviders
        return available.contains(preferred) ? preferred : available.first ?? .codex
    }
}

private enum QuotaDisplayMode: AppearanceChoice {
    case icons, all
    var title: String {
        self == .icons ? L10n.t("点图标切换", "By icon") : L10n.t("全部展示", "Show all")
    }
}

struct QuotaDisplayOptions: View {
    @Binding var showAll: Bool
    var body: some View {
        HStack(spacing: 8) {
            Text(L10n.t("额度显示", "Quota display")).font(.system(size: 13))
            Spacer(minLength: 0)
            AppearanceChoices<QuotaDisplayMode>(selection: Binding(
                get: { showAll ? .all : .icons }, set: { showAll = $0 == .all }
            )).frame(width: 185)
        }
    }
}

struct DynamicQuotaOptions: View {
    @ObservedObject var monitor: QuotaMonitor
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            QuotaDisplayOptions(showAll: $monitor.displayPreferences.dynamicAll)
            if monitor.displayPreferences.dynamicAll {
                SettingsSwitchRow(title: L10n.t("紧凑显示，每行两个账号", "Compact, two accounts per row"), isOn: $monitor.displayPreferences.compact)
                    .padding(.leading, 16)
            }
            Text(L10n.t("适用于刘海、顶部把手和水晶悬浮球，可与状态栏分别设置。",
                        "Applies to the notch, top handle and crystal orb. Set the menu bar layout separately."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct QuotaLogo: View {
    let provider: QuotaProvider
    let size: CGFloat

    // Read the installed app's icon once. CLI-only installations have no app bundle.
    @MainActor private static let icons: [QuotaProvider: NSImage] = {
        #if SKYLIGHT_TEST
        if CommandLine.arguments.contains("--cli-only") { return [:] }
        #endif
        var result: [QuotaProvider: NSImage] = [:]
        for service in QuotaProvider.allCases {
            let id = service == .codex ? "com.openai.codex" : "com.google.antigravity"
            let candidates = service == .codex ? ["Codex", "ChatGPT"] : ["Antigravity"]
            let paths = candidates.map { URL(fileURLWithPath: "/Applications/\($0).app") }
            for url in [NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)].compactMap({ $0 }) + paths {
                guard let bundle = Bundle(url: url), bundle.bundleIdentifier == id else { continue }
                let file = service == .codex ? "electron" : "icon"
                if let resource = bundle.url(forResource: file, withExtension: "icns"),
                   let image = NSImage(contentsOf: resource), image.isValid {
                    result[service] = image
                    break
                }
            }
        }
        return result
    }()

    var body: some View {
        Group {
            if let icon = Self.icons[provider] {
                Image(nsImage: icon).resizable().interpolation(.high).scaledToFit()
            } else {
                Image(systemName: provider.symbol)
                    .font(.system(size: size * 0.58, weight: .semibold)).foregroundStyle(provider.tint)
                    .frame(width: size, height: size)
                    .background(provider.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: size * 0.28))
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }
}

struct QuotaProviderPicker: View {
    @ObservedObject var monitor: QuotaMonitor
    var notch = false
    var body: some View {
        HStack(spacing: 2) {
            ForEach(monitor.availableProviders) { provider in
                let selected = monitor.selectedProvider(notch: notch) == provider
                Button {
                    if notch { monitor.notchProvider = provider }
                    else { monitor.dashboardProvider = provider }
                } label: {
                    QuotaLogo(provider: provider, size: notch ? 19 : 24)
                        .frame(width: notch ? 29 : 36, height: notch ? 21 : 29)
                        .background(.primary.opacity(selected ? 0.19 : 0), in: Capsule())
                        .opacity(selected ? 1 : 0.63)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain).help(provider.title).accessibilityLabel(provider.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2).background(.primary.opacity(0.07), in: Capsule())
    }
}

struct QuotaSummary: View {
    let provider: QuotaProvider
    let name: String
    let state: ProviderState
    let windows: [QuotaWindow]
    var detail: String?

    var body: some View {
        let now = Date()
        let warning = state.error != nil || state.snapshot?.isStale(at: now) == true || state.snapshot?.restricted == true
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                QuotaLogo(provider: provider, size: 18)
                Text(verbatim: name).font(.system(size: 12, weight: .semibold)).truncationMode(.middle)
                Spacer(minLength: 0)
                if warning { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                if let detail {
                    Text(verbatim: detail).font(.caption2).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.system(size: 9)).foregroundStyle(.secondary)
                }
            }
            if windows.isEmpty {
                Text(state.error?.title(provider) ?? (state.snapshot == nil ? L10n.t("正在查询…", "Checking…") : L10n.t("暂无额度数据", "No usage data")))
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 5) {
                    ForEach(Array(windows.prefix(2).enumerated()), id: \.offset) { _, window in
                        let due = window.isDue(at: now)
                        let percent = due ? nil : window.remaining
                        HStack(spacing: 4) {
                            if let percent {
                                ZStack {
                                    Circle().stroke(.primary.opacity(0.12), lineWidth: 2.6)
                                    Circle().trim(from: 0, to: CGFloat(max(0, min(1, percent / 100))))
                                        .stroke(warning || percent < 15 ? Color.orange : provider.tint,
                                                style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                                        .rotationEffect(.degrees(-90))
                                }.frame(width: 19, height: 19)
                            }
                            VStack(alignment: .leading, spacing: 0) {
                                Text(window.minutes == 10080 ? L10n.t("每周", "Weekly") : window.shortTitle)
                                    .font(.system(size: 9)).foregroundStyle(.secondary)
                                Text(due ? "—" : window.remainingText).monospacedDigit().font(.system(size: 11, weight: .semibold))
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }.lineLimit(1).minimumScaleFactor(0.85).accessibilityElement(children: .combine)
    }
}
