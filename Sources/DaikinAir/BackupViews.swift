import SwiftUI
import UniformTypeIdentifiers

struct BackupSettingsRow: View {
    @ObservedObject var meter: Meter
    var body: some View {
        Button {
            meter.refreshStorageBreakdown()
            AuxiliaryWindows.shared.present(.backup, title: L10n.t("备份与恢复", "Backup & Restore")) {
                BackupView(meter: meter)
            }
            AuxiliaryWindows.shared.updateAppearance(meter.windowTheme)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.accentColor).frame(width: 24, height: 24)
                    .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 7))
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t("备份与恢复", "Backup & Restore")).font(.system(size: 13, weight: .medium))
                    Text(L10n.t("按类别导出或导入配置与历史数据", "Export or import settings and history by category"))
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            }
            .padding(.vertical, 6).padding(.horizontal, 8)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(meter.storageBusy)
    }
}

@MainActor private final class BackupSelection: ObservableObject {
    @Published var restoring = false
    @Published var selected: Set<BackupPart>
    init(selected: Set<BackupPart>) { self.selected = selected }
    @Published var source: (URL, BackupArchive.Preview)?
    @Published var confirming = false
    @Published var message = ""
    @Published var failure = false
    @Published var running = false

    var available: Set<BackupPart> {
        restoring ? source?.1.manifest.available ?? [] : Set(BackupPart.allCases)
    }

    func reset() {
        source = nil
        selected = restoring ? [] : Set(BackupPart.settings)
        message = ""
    }

    func set(_ parts: Set<BackupPart>, enabled: Bool) {
        if enabled { selected.formUnion(parts.intersection(available)) }
        else { selected.subtract(parts) }
        message = ""
    }

    func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: BackupArchive.suffix) ?? .data]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        reset()
        running = true
        Task {
            defer { running = false }
            do {
                let preview = try await Task.detached(priority: .utility) { try BackupArchive.inspect(url) }.value
                source = (url, preview)
                selected = preview.manifest.available
            } catch { report(error) }
        }
    }

    func save(_ meter: Meter) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: BackupArchive.suffix) ?? .data]
        panel.nameFieldStringValue = "Skylight-" + ISO8601DateFormatter().string(from: Date()).prefix(10) + "." + BackupArchive.suffix
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url, !meter.storageBusy else { return }
        let manifest = BackupManifest(settings: .capture(meter, selected: selected),
                                      history: selected.intersection(BackupPart.records))
        let stores = meter.backupStores
        if manifest.history.contains(where: { $0 != .air }) { meter.traffic.flushPendingToStore() }
        start(meter)
        Task {
            defer { finish(meter) }
            do {
                try await Task.detached(priority: .utility) {
                    try BackupArchive.write(to: url, manifest: manifest, stores: stores)
                }.value
                message = L10n.t("已导出", "Exported") + " · " + url.lastPathComponent
            } catch { report(error) }
        }
    }

    func restore(_ meter: Meter) {
        guard let (url, preview) = source, !meter.storageBusy, !selected.isEmpty else { return }
        let parts = selected
        guard !(parts.contains(.awake) && meter.awake.isActive || parts.contains(.quota) && meter.quota.managing != nil)
        else { report(BackupFailure.busy); return }
        let stores = meter.backupStores
        let history = parts.intersection(BackupPart.records)
        if history.contains(where: { $0 != .air }) { meter.traffic.flushPendingToStore() }
        start(meter)
        Task {
            defer { finish(meter) }
            do {
                let added = try await Task.detached(priority: .utility) {
                    try BackupArchive.restore(url, preview: preview, selected: parts, stores: stores)
                }.value
                if !history.isEmpty { meter.refreshRestoredHistory() }
                do {
                    try preview.manifest.settings.apply(to: meter, selected: parts)
                } catch {
                    report(error)
                    if !history.isEmpty { message = L10n.t("已补入 \(added) 条记录。", "\(added) records added. ") + message }
                    return
                }
                message = history.isEmpty ? L10n.t("已恢复选中的配置。", "Selected settings restored.")
                    : L10n.t("导入完成，新增 \(added) 条历史记录。", "Import complete. Added \(added) records.")
            } catch { report(error) }
        }
    }

    private func start(_ meter: Meter) {
        running = true
        meter.storageBusy = true
        failure = false
        message = ""
    }
    private func finish(_ meter: Meter) {
        meter.storageBusy = false
        running = false
    }
    private func report(_ error: Error) {
        failure = true
        switch error {
        case BackupFailure.busy:
            message = L10n.t("常醒或账号管理正在使用中。请稍后重试，或取消勾选对应配置。", "Awake or account management is active. Retry later or deselect the relevant settings.")
        case BackupFailure.unsupported:
            message = L10n.t("不支持这个备份版本。", "Unsupported backup version.")
        case BackupFailure.write, BackupFailure.unavailable:
            message = L10n.t("无法读写文件或数据库，请检查可用空间和权限后重试。", "Cannot access the file or database. Check free space and permissions.")
        default:
            message = restoring ? L10n.t("备份无效、内容已变更或文件不完整，请重新选择。", "Invalid, changed or incomplete backup. Choose a file again.")
                : L10n.t("导出失败，请检查保存位置并重试。", "Export failed. Check the save location and retry.")
        }
    }
}

private enum BackupAction: AppearanceChoice {
    case export, restore
    var title: String {
        self == .export ? L10n.t("导出备份", "Export") : L10n.t("导入备份", "Import")
    }
}

struct BackupView: View {
    @ObservedObject var meter: Meter
    @StateObject private var ui: BackupSelection

    init(meter: Meter, selected: Set<BackupPart> = Set(BackupPart.settings)) {
        self.meter = meter
        _ui = StateObject(wrappedValue: BackupSelection(selected: selected))
    }

    private var breakdown: StorageBreakdown {
        ui.restoring ? ui.source?.1.breakdown ?? StorageBreakdown() : meter.storageBreakdown
    }

    private var history: Binding<Set<StorageCategory>> {
        Binding(get: { Set(ui.selected.compactMap(\.history)) }, set: { selection in
            ui.selected = ui.selected.subtracting(BackupPart.records)
                .union(BackupPart.records.filter { $0.history.map(selection.contains) == true })
                .intersection(ui.available)
            ui.message = ""
        })
    }

    private func groupTitle(_ name: String, parts: [BackupPart]) -> some View {
        let full = Set(parts).isSubset(of: ui.selected)
        return HStack {
            Text(name).font(.system(size: 13, weight: .semibold))
            Spacer()
            Button(full ? L10n.t("取消全选", "Clear") : L10n.t("全选", "Select all")) {
                ui.set(Set(parts), enabled: !full)
            }.buttonStyle(.link).font(.system(size: 11.5))
        }
    }

    private func settingsCard(_ parts: [BackupPart]) -> some View {
        VStack(spacing: 0) {
            ForEach(parts) { part in
                let checked = ui.selected.contains(part)
                Button { ui.set([part], enabled: !checked) } label: {
                    HStack(spacing: 10) {
                        StorageCheckmark(isSelected: checked, tint: .accentColor)
                        Text(part.title).font(.system(size: 13, weight: .medium))
                        Spacer(minLength: 4)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(checked ? .isSelected : [])
                if part != parts.last { Divider().opacity(0.35).padding(.leading, 40) }
            }
        }
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.75))
    }

    private var contents: some View {
        let settings = BackupPart.settings.filter(ui.available.contains)
        let records = BackupPart.records.filter(ui.available.contains)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                AppearanceChoices<BackupAction>(selection: Binding(
                    get: { ui.restoring ? .restore : .export },
                    set: { action in
                        guard ui.restoring != (action == .restore) else { return }
                        ui.restoring = action == .restore
                        ui.reset()
                        if !ui.restoring { meter.refreshStorageBreakdown() }
                    }
                )).frame(width: 202)
                if ui.restoring, ui.source != nil {
                    Spacer()
                    Button(L10n.t("更换文件…", "Change file…")) { ui.chooseFile() }.buttonStyle(.link)
                }
            }
            if ui.restoring, ui.source == nil {
                VStack(spacing: 14) {
                    Image(systemName: "doc.badge.arrow.up").font(.system(size: 40)).foregroundStyle(.secondary)
                    Text(L10n.t("选择 Skylight 备份，查看可恢复的项目。", "Choose a Skylight backup to see what you can restore."))
                    Button(L10n.t("选择备份文件…", "Choose backup…")) { ui.chooseFile() }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                }.frame(maxWidth: .infinity).padding(.vertical, 72)
            } else if let (url, preview) = ui.source {
                HStack {
                    Text(verbatim: url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Text(preview.manifest.created, style: .date).foregroundStyle(.secondary)
                }.font(.callout)
            }
            if !settings.isEmpty {
                VStack(spacing: 7) {
                    groupTitle(L10n.t("配置", "Settings"), parts: settings)
                    settingsCard(settings)
                }
            }
            if !records.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    groupTitle(L10n.t("历史存储", "History"), parts: records)
                    StorageCategoryList(breakdown: breakdown, categories: records.compactMap(\.history), selected: history)
                    Text(ui.restoring ? L10n.t("显示备份文件中各类历史记录的大小。", "Sizes reflect history in this backup.")
                         : L10n.t("显示本机历史占用，导出文件的大小可能不同。", "Local history usage may differ from the exported file size."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(ui.restoring
                    ? L10n.t("仅替换勾选的配置。历史记录只补缺失项。请只导入可信备份。", "Only selected settings are replaced. Existing records are kept. Only import trusted files.")
                    : L10n.t("不含登录凭据、对话、传感器连接、系统授权、合盖或锁屏策略和单个网络限额。", "Excludes credentials, chats, sensor connections, permissions, lid and lock policies, and per-network limits."))
                Text(history.wrappedValue.isEmpty
                    ? L10n.t("备份文件未加密，请妥善保管。", "Backup files are unencrypted. Keep them private.")
                    : L10n.t("文件未加密。历史可能包含设备和网络标识、应用名称及访问过的域名，请妥善保管。", "Unencrypted. History can include device and network IDs, app names and visited domains. Keep it private."))
            }.font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
    }

    private var footer: some View {
        let size = HistoryMaintenance.formatBytes(breakdown.selectedBytes(history.wrappedValue))
        return HStack(spacing: 12) {
            if ui.running {
                Text(L10n.t("正在处理…", "Working…"))
            } else if !ui.message.isEmpty {
                Text(verbatim: ui.message).foregroundStyle(ui.failure ? Color.orange : Color.primary)
                    .lineLimit(3).truncationMode(.middle).textSelection(.enabled)
            } else {
                Text(L10n.t("已选 \(ui.selected.count) 项", "\(ui.selected.count) selected")).foregroundStyle(.secondary)
                if !history.wrappedValue.isEmpty {
                    Text(L10n.t("历史 \(size)", "History \(size)")).monospacedDigit().fontWeight(.semibold)
                }
            }
            Spacer(minLength: 0)
            Button {
                if ui.restoring { ui.confirming = true } else { ui.save(meter) }
            } label: {
                Text(ui.restoring ? L10n.t("导入所选项", "Import selected") : L10n.t("导出…", "Export…"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white).padding(.horizontal, 22).frame(minWidth: 112, minHeight: 34)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .opacity(ui.running || ui.selected.isEmpty || meter.storageBusy ? 0.45 : 1)
            .disabled(ui.running || ui.selected.isEmpty || meter.storageBusy)
        }.font(.callout).padding(.horizontal, 20).padding(.vertical, 12)
    }

    var body: some View {
        let _ = meter.language
        VStack(alignment: .leading, spacing: 0) {
            StoragePanelHeader(title: L10n.t("备份与恢复", "Backup & Restore"),
                subtitle: L10n.t("按类别迁移配置和历史记录", "Transfer selected settings and history"),
                busy: ui.running, refresh: ui.restoring ? nil : { meter.refreshStorageBreakdown() },
                onClose: { AuxiliaryWindows.shared.close(.backup) })
                .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 12)
            Divider().opacity(0.45)
            ScrollView { contents }.disabled(ui.running)
            Divider().opacity(0.45)
            footer
        }
        .frame(height: min(718, (NSScreen.main?.visibleFrame.height ?? 760) - 36))
        .modifier(StoragePanelSurface())
        .alert(L10n.t("恢复所选项目？", "Restore selected items?"), isPresented: $ui.confirming) {
            Button(L10n.t("取消", "Cancel"), role: .cancel) {}
            Button(L10n.t("恢复", "Restore")) { ui.restore(meter) }
        } message: {
            Text(L10n.t("选中的配置将被替换，历史记录将合并。未勾选的项目保持不变。", "Replace selected settings and merge history. Unselected items stay unchanged."))
        }
    }
}
