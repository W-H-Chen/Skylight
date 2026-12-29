import SwiftUI

struct AccountBadges: View {
    let labels: AccountLabels

    var body: some View {
        let filters = labels.filters
        if !filters.isEmpty {
            let summary = filters.map(\.title).joined(separator: "  ")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) {
                    ForEach(filters) { item in
                        let color: Color = item.isGroup ? .accentColor : .secondary
                        HStack(spacing: 3) {
                            if item.isGroup { Image(systemName: "folder") }
                            Text(verbatim: item.title)
                        }
                        .foregroundStyle(color)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(color.opacity(0.10), in: Capsule())
                    }
                }.fixedSize()
                Text(verbatim: summary).lineLimit(2).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.caption.weight(.medium))
            .help(summary)
        }
    }
}

struct AccountFilterMenu: View {
    @ObservedObject var monitor: QuotaMonitor
    @Binding var selection: AccountFilter?

    var body: some View {
        let choices = monitor.filters
        HStack(spacing: 7) {
            Menu {
                Button { selection = nil } label: {
                    let all = L10n.t("全部账号", "All accounts")
                    if selection == nil { Label(all, systemImage: "checkmark") }
                    else { Text(all) }
                }
                ForEach([true, false], id: \.self) { groups in
                    let items = choices.filter { $0.isGroup == groups }
                    if !items.isEmpty {
                        Section(groups ? L10n.t("分组", "Groups") : L10n.t("标签", "Tags")) {
                            ForEach(items) { item in
                                Button { selection = item } label: {
                                    if item == selection { Label(item.title, systemImage: "checkmark") }
                                    else { Text(verbatim: item.title) }
                                }
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: selection == nil ? "line.3.horizontal.decrease.circle" :
                            selection?.isGroup == true ? "folder" : "tag")
                    Text(verbatim: selection?.title ?? L10n.t("全部账号", "All accounts")).lineLimit(1)
                    Text("\(monitor.matching(selection).count)").monospacedDigit().foregroundStyle(.secondary)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                }
                .font(.callout.weight(.medium))
                .contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            .help(L10n.t("按分组或标签筛选，不影响后台刷新", "Filter by group or tag without changing refresh intervals"))
            if selection != nil {
                Button { selection = nil } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain).accessibilityLabel(L10n.t("清除筛选", "Clear filter"))
            }
            Spacer(minLength: 0)
        }
    }
}

struct CodexProfilesView: View {
    @ObservedObject var monitor: QuotaMonitor
    @Binding var configuring: Bool
    @MainActor private final class Options: ObservableObject {
        @Published var method = CodexLoginMethod.browser
        @Published var editing: QuotaTarget?
        @Published var removing: UUID?
    }
    @StateObject private var ui = Options()

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    heading.fixedSize()
                    Spacer(minLength: 0)
                    actions.fixedSize()
                }
                VStack(alignment: .leading, spacing: 7) {
                    heading
                    actions
                }
            }
            Text(L10n.t("新账号由 Codex 单独保存在系统钥匙串中，不切换本机登录。添加后点「…」改名、分组或贴标签。",
                        "Codex saves each sign-in separately in Keychain. Your local login stays active. Use … to rename, group or tag an account."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if monitor.states[.codex]?.error == .missingTool || monitor.profileIssues.values.contains(.missingTool) {
                CLIInstallOptions(provider: .codex, upgrade: false)
            }
            // A code must be visible immediately, including when the list is long.
            if let pending = monitor.profiles.first(where: { $0.id == monitor.managing }) {
                account(pending.target, profile: pending)
            }
            account(.codex)
            ForEach(monitor.profiles.filter { $0.id != monitor.managing }) { profile in
                account(profile.target, profile: profile)
            }
        }
        .onChange(of: monitor.managing) { if $0 != nil { reset() } }
    }

    private var heading: some View {
        HStack(spacing: 8) {
            ProviderMark(provider: .codex)
            Text("Codex").font(.headline)
        }
    }

    // The menu and the large window can be opened in either order mid-login.
    // Show the in-flight method even in a newly created view.
    private var method: CodexLoginMethod {
        if case .signIn(let pending) = monitor.accountAction { return pending }
        return ui.method
    }

    private var actions: some View {
        HStack(spacing: 9) {
            Menu {
                Picker(L10n.t("登录方式", "Sign-in method"),
                       selection: Binding(get: { method }, set: { ui.method = $0 })) {
                    ForEach(CodexLoginMethod.allCases) { method in
                        Text(method.title).tag(method)
                    }
                }.pickerStyle(.inline)
            } label: {
                Text(method.title).lineLimit(1)
            }
            .fixedSize()
            .accessibilityLabel(L10n.t("登录方式", "Sign-in method"))
            Button {
                reset()
                configuring = true
                monitor.addProfile(method: method)
            } label: {
                Label(L10n.t("添加账号", "Add account"), systemImage: "plus").fixedSize()
            }
            .buttonStyle(.borderedProminent)
        }
        .controlSize(.small)
        .disabled(monitor.managing != nil || monitor.suspended)
    }

    @ViewBuilder private func account(_ target: QuotaTarget, profile: CodexProfile? = nil) -> some View {
        Divider()
        let name = monitor.alias(target) ?? "Codex"
        let managing = profile != nil && monitor.managing == profile?.id
        let enabled = profile?.enabled ?? monitor.enabled.contains(.codex)
        let state = monitor.states[target] ?? ProviderState()
        let active = enabled && !managing
        VStack(alignment: .leading, spacing: 7) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 15) {
                    identity(name, profile, state).frame(minWidth: 170, maxWidth: .infinity, alignment: .leading)
                    if active {
                        limits(state, detailed: true).frame(width: 290)
                        QuotaUpdateButton(monitor: monitor, target: target, now: Date(), showRefreshIcon: true).fixedSize()
                    }
                    tools(target, profile, name, enabled).fixedSize()
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        identity(name, profile, state)
                        Spacer(minLength: 0)
                        tools(target, profile, name, enabled).fixedSize()
                    }
                    if active {
                        HStack(spacing: 12) {
                            limits(state)
                            Spacer(minLength: 0)
                            QuotaUpdateButton(monitor: monitor, target: target, now: Date(), showRefreshIcon: true).fixedSize()
                        }
                    }
                }
            }
            if managing {
                loginProgress
            } else if ui.editing == target {
                AccountLabelsEditor(monitor: monitor, target: target, finish: reset).id(target)
            } else if let profile, ui.removing == profile.id {
                confirmation(profile)
            } else {
                if let profile, let error = monitor.profileIssues[profile.id] {
                    Text(error.title(.codex)).font(.caption).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                AccountBadges(labels: monitor.labels(for: target))
            }
        }
    }

    private func identity(_ name: String, _ profile: CodexProfile?, _ state: ProviderState) -> some View {
        let tint = QuotaProvider.codex.tint
        return HStack(spacing: 9) {
            ZStack {
                Circle().fill(tint.opacity(0.12))
                if profile == nil { Image(systemName: "laptopcomputer") }
                else { Text(verbatim: String(name.prefix(1)).uppercased()).font(.callout.bold()) }
            }
            .foregroundStyle(tint).frame(width: 30, height: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: name).lineLimit(1).truncationMode(.middle).font(.body.weight(.medium))
                        .help(name)
                    if let plan = state.snapshot?.plan {
                        Text(verbatim: plan).font(.caption.weight(.medium)).lineLimit(1)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.primary.opacity(0.065), in: Capsule())
                    }
                }
                if let profile {
                    let date = profile.signedInAt.map { String(QuotaClock.absolute($0).prefix(10)) }
                    let info = [profile.hint, date.map { L10n.t("\($0) 登录", "Signed in \($0)") }]
                        .compactMap { $0 }.joined(separator: " · ")
                    if !info.isEmpty {
                        Text(verbatim: info).font(.caption).foregroundStyle(.secondary)
                            .lineLimit(2).help(info).privacySensitive()
                    } else if !profile.connected {
                        Text(L10n.t("待登录", "Not signed in")).font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    Text(L10n.t("跟随本机 Codex 登录", "Follows your local Codex login"))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
    }

    @ViewBuilder private func limits(_ state: ProviderState, detailed: Bool = false) -> some View {
        let now = Date()
        if let snapshot = state.snapshot, !snapshot.ordinary.isEmpty {
            VStack(spacing: 3) {
                ForEach(Array(snapshot.ordinary.prefix(2).enumerated()), id: \.offset) { _, item in
                    let due = item.isDue(at: now)
                    HStack(spacing: 5) {
                        Text(detailed ? item.title : item.shortTitle).lineLimit(1)
                            .frame(width: detailed ? 48 : 26, alignment: .leading)
                        if !due && item.remaining != nil {
                            QuotaBar(window: item, tint: QuotaProvider.codex.tint, stale: snapshot.isStale(at: now))
                        } else {
                            Capsule().fill(Color.primary.opacity(0.10)).frame(height: 5)
                        }
                        let left = due ? "—" : item.remainingText
                        Text(detailed ? L10n.t("剩余 \(left)", "\(left) left") : left)
                            .monospacedDigit().frame(width: detailed ? 69 : 40, alignment: .trailing)
                            .foregroundStyle(!due && (item.remaining ?? 100) <= 10 ? Color.red : .secondary)
                        if detailed {
                            let remaining = item.resetsAt.map { QuotaClock.remaining($0, from: now) }
                            HStack(spacing: 3) {
                                Image(systemName: "clock")
                                Text(remaining ?? "—").monospacedDigit()
                            }
                            .foregroundStyle(.secondary).lineLimit(1)
                            .frame(width: 62, alignment: .leading)
                            .accessibilityLabel(QuotaClock.reset(item.resetsAt, from: now))
                        }
                    }
                    .font(.caption)
                    .help(QuotaClock.reset(item.resetsAt, from: now))
                    .accessibilityElement(children: .combine)
                }
            }
        } else {
            let text = state.error?.title(.codex) ?? (state.running ? L10n.t("刷新中…", "Refreshing…") :
                                                      L10n.t("暂无额度数据", "No quota data"))
            Text(text).font(.caption).lineLimit(2).foregroundStyle(state.error == nil ? Color.secondary : .orange)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private func tools(_ target: QuotaTarget, _ profile: CodexProfile?, _ name: String,
                                    _ enabled: Bool) -> some View {
        if let profile, monitor.managing == profile.id {
            HStack {
                ProgressView().controlSize(.small)
                if monitor.accountAction?.isLogin == true {
                    Button(L10n.t("取消", "Cancel")) { monitor.cancelLogin() }.controlSize(.small)
                }
            }
        } else {
            HStack(spacing: 8) {
                if let profile, !profile.connected || monitor.states[target]?.error == .signIn {
                    Button(L10n.t("登录", "Sign in")) { monitor.manage(.signIn(method), id: profile.id) }
                        .controlSize(.small).disabled(monitor.managing != nil)
                }
                Menu {
                    Button(L10n.t("编辑名称、分组和标签…", "Edit name, group and tags…")) {
                        configuring = true
                        ui.removing = nil
                        ui.editing = target
                    }
                    if let profile {
                        Menu(L10n.t("重新登录", "Sign in again")) {
                            ForEach(CodexLoginMethod.allCases) { method in
                                Button(method.title) { monitor.manage(.signIn(method), id: profile.id) }
                            }
                        }
                        Divider()
                        Button(L10n.t("退出并移除…", "Sign out and remove…"), role: .destructive) {
                            ui.editing = nil
                            ui.removing = profile.id
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 22, height: 22).contentShape(Rectangle())
                }
                .fixedSize().menuStyle(.borderlessButton).menuIndicator(.hidden)
                .accessibilityLabel(L10n.t("管理 \(name)", "Manage \(name)"))
                .help(L10n.t("编辑名称、分组和标签", "Edit name, group and tags"))
                .disabled(monitor.managing != nil)
                if profile?.connected != false {
                    Toggle(name, isOn: Binding(get: { enabled }, set: { value in
                        configuring = true
                        if let profile { monitor.setProfile(profile.id, enabled: value) }
                        else { monitor.setEnabled(.codex, value) }
                    }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
                    .help(L10n.t("开启或暂停这个账号的额度查询", "Enable or pause quota checks for this account"))
                }
            }
        }
    }

    @ViewBuilder private var loginProgress: some View {
        if let prompt = monitor.devicePrompt {
            HStack(spacing: 12) {
                Text(verbatim: prompt.code).font(.system(.headline, design: .monospaced))
                    .textSelection(.enabled).privacySensitive()
                Link(L10n.t("打开验证页 ↗", "Open verification ↗"), destination: CodexDevicePrompt.page)
                    .font(.callout)
            }
            Text(L10n.t("仅在 auth.openai.com/codex/device 输入此代码，请勿分享。",
                        "Enter this code only at auth.openai.com/codex/device. Never share it."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        } else {
            let text = monitor.accountAction == .remove ? L10n.t("正在移除…", "Removing…") :
                monitor.accountAction == .signIn(.deviceCode) ? L10n.t("正在获取设备代码…", "Requesting a device code…") :
                L10n.t("请在浏览器中确认要添加的 ChatGPT 账号。", "Confirm the ChatGPT account in your browser.")
            Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func confirmation(_ account: CodexProfile) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(L10n.t("只移除 Skylight 中「\(account.label)」的独立登录和本地配置，保留本机 Codex 登录。",
                        "Remove only the separate Skylight login and settings for \(account.label). The current Codex CLI stays signed in."))
                .font(.caption).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(L10n.t("取消", "Cancel")) { reset() }
                Button(L10n.t("确认移除", "Remove"), role: .destructive) {
                    reset()
                    monitor.manage(.remove, id: account.id)
                }.disabled(monitor.managing != nil)
            }.controlSize(.small)
        }
    }

    private func reset() {
        ui.editing = nil
        ui.removing = nil
    }
}

struct AccountLabelsEditor: View {
    @ObservedObject var monitor: QuotaMonitor
    let target: QuotaTarget
    let finish: () -> Void

    @MainActor private final class Draft: ObservableObject {
        @Published var name: String
        @Published var group: String
        @Published var tags: String
        init(_ labels: AccountLabels) {
            name = labels.name
            group = labels.group
            tags = labels.tags.joined(separator: ", ")
        }
    }
    @StateObject private var draft: Draft

    private func save(_ labels: AccountLabels) {
        monitor.organize(target, labels: labels)
        finish()
    }

    init(monitor: QuotaMonitor, target: QuotaTarget, finish: @escaping () -> Void) {
        self.monitor = monitor
        self.target = target
        self.finish = finish
        _draft = StateObject(wrappedValue: Draft(monitor.labels(for: target)))
    }

    var body: some View {
        let labels = AccountLabels.parse(name: draft.name, group: draft.group, tags: draft.tags)
        let valid = labels.map { monitor.canUse($0, for: target) } ?? false
        VStack(alignment: .leading, spacing: 8) {
            Grid(alignment: .leading, horizontalSpacing: 9, verticalSpacing: 7) {
                GridRow {
                    Text(L10n.t("名称", "Name"))
                    TextField(L10n.t("留空使用自动名称", "Automatic if empty"), text: $draft.name)
                        .accessibilityLabel(L10n.t("名称", "Name"))
                }
                GridRow {
                    Text(L10n.t("分组", "Group"))
                    HStack(spacing: 4) {
                        TextField(L10n.t("如「工作」", "e.g. Work"), text: $draft.group)
                            .accessibilityLabel(L10n.t("分组", "Group"))
                        let groups = ([monitor.localLabels] + monitor.profiles.map(\.labels)).map(\.group)
                        let choices = Set(groups.filter { !$0.isEmpty }).sorted()
                        if !choices.isEmpty {
                            Menu {
                                ForEach(choices, id: \.self) { group in
                                    Button(group) { draft.group = group }
                                }
                            } label: { Image(systemName: "folder") }
                            .fixedSize().accessibilityLabel(L10n.t("已有分组", "Existing groups"))
                        }
                    }
                }
                GridRow {
                    Text(L10n.t("标签", "Tags"))
                    TextField(L10n.t("用逗号分隔，如「写作，代码」", "Separate tags with commas"), text: $draft.tags)
                        .accessibilityLabel(L10n.t("标签", "Tags"))
                }
            }
            .textFieldStyle(.roundedBorder).font(.callout)
            .onSubmit { if valid, let labels, monitor.managing == nil { save(labels) } }
            if !valid {
                Text(labels == nil ?
                    L10n.t("名称、分组、标签分别最多 24、16、12 个字，最多 6 个标签。请勿填写邮箱或密钥。",
                           "Use up to 24 characters for the name, 16 for the group and 12 per tag, up to 6 tags. Avoid emails and secrets.") :
                    L10n.t("该名称已占用，请换一个。", "That name is already in use."))
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            } else if target == .codex {
                Text(L10n.t("这些标记跟随本机登录位置，在 Codex 换号后仍会保留。",
                            "Labels stay with the local login slot when you switch accounts in Codex."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button(L10n.t("取消", "Cancel"), action: finish)
                Button(L10n.t("保存", "Save")) {
                    if let labels { save(labels) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!valid || monitor.managing != nil)
            }
        }
        .controlSize(.small).padding(10)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
    }
}
