import SwiftUI

enum CLIInstallMethod: String, CaseIterable {
    case google = "agy-google", brewAgy = "agy-brew", upgradeAgy = "agy-upgrade"
    case npm = "codex-npm", brewCodex = "codex-brew"

    static func choices(for provider: QuotaProvider, upgrade: Bool) -> [Self] {
        switch provider {
        case .antigravity: return [.google, upgrade ? .upgradeAgy : .brewAgy]
        case .codex: return [.brewCodex, .npm]
        }
    }

    var title: String {
        switch self {
        case .google: return L10n.t("官方脚本 · curl", "Google · curl")
        case .npm: return "npm"
        default: return "Homebrew"
        }
    }

    // Show, copy and run the same bundled command. No account data, pasted
    // content, shell interpolation from the UI, or writable temporary launcher.
    var script: URL? {
        #if SKYLIGHT_TEST
        return URL(fileURLWithPath: "Resources/CLI/\(rawValue).command")
        #else
        return Bundle.main.url(forResource: rawValue, withExtension: "command", subdirectory: "CLI")
        #endif
    }

    var command: String? {
        guard let script, let text = try? String(contentsOf: script, encoding: .utf8),
              text.hasPrefix("#!/bin/bash\n") else { return nil }
        return String(text.dropFirst("#!/bin/bash\n".count)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct CLIInstallOptions: View {
    let provider: QuotaProvider
    let upgrade: Bool
    @MainActor private final class Model: ObservableObject {
        @Published var selected: CLIInstallMethod?
        @Published var copied: CLIInstallMethod?
        @Published var failed = false
        @Published var opened = false
    }
    @StateObject private var ui = Model()

    private var action: String { upgrade ? L10n.t("更新", "Update") : L10n.t("安装", "Install") }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(CLIInstallMethod.choices(for: provider, upgrade: upgrade), id: \.self) { method in
                HStack(spacing: 7) {
                    Text(method.title).font(.callout.weight(.medium))
                    Spacer(minLength: 0)
                    Button {
                        guard let command = method.command else { ui.failed = true; return }
                        NSPasteboard.general.clearContents()
                        if NSPasteboard.general.setString(command, forType: .string) { ui.copied = method }
                    } label: {
                        Text(ui.copied == method ? L10n.t("已复制", "Copied") : L10n.t("复制", "Copy"))
                    }
                    .accessibilityLabel(L10n.t("复制命令", "Copy command") + " " + method.title)
                    .help(L10n.t("复制命令", "Copy command"))
                    Button(action) { ui.selected = method }
                        .accessibilityLabel(action + " · " + method.title)
                }.controlSize(.small)
            }
            if ui.failed {
                Text(L10n.t("无法启动安装，请查看接入说明。", "Could not start. See the setup guide."))
                    .font(.caption).foregroundStyle(.orange)
            } else if ui.opened {
                Text(L10n.t("请在终端完成操作，登录后刷新额度。", "Finish in Terminal, sign in, then refresh."))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(9).background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        .alert(L10n.t("在终端中继续？", "Continue in Terminal?"),
               isPresented: Binding(get: { ui.selected != nil }, set: { if !$0 { ui.selected = nil } }),
               presenting: ui.selected) { method in
            Button(L10n.t("取消", "Cancel"), role: .cancel) {}
            if method.command != nil {
                Button(action) { launch(method) }
            }
        } message: { method in
            Text(method.command.map { L10n.t("将运行以下命令。完成后请登录并刷新额度。", "This runs the command below. Sign in and refresh after installation.") + "\n\n" + $0 }
                 ?? L10n.t("未找到安装命令。", "Installation command unavailable."))
        }
    }

    private func launch(_ method: CLIInstallMethod) {
        #if !SKYLIGHT_TEST
        guard let script = method.script, FileManager.default.isExecutableFile(atPath: script.path) else {
            ui.failed = true
            return
        }
        let terminal = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
        let config = NSWorkspace.OpenConfiguration()
        config.addsToRecentItems = false
        ui.failed = false
        Task { @MainActor in
            do {
                _ = try await NSWorkspace.shared.open([script], withApplicationAt: terminal, configuration: config)
                ui.opened = true
            } catch { ui.failed = true }
        }
        #endif
    }
}
