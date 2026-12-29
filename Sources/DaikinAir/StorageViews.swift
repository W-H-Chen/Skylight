import SwiftUI

@MainActor
private final class StoragePanelUIState: ObservableObject {
    @Published var selectedCategories: Set<StorageCategory> = Set(StorageCategory.allCases)
    @Published var cleanRange: StorageCleanRange = .olderThan90Days
    @Published var compressRange: StorageCompressRange = .olderThan1Month
    @Published var confirmClean = false
    @Published var confirmCompress = false
    @Published var pendingLimit: StorageLimitOption?
}

@MainActor
private final class StorageSliderDragState: ObservableObject {
    @Published var dragIndex: Int?
}

struct HistoryStorageView: View {
    @ObservedObject var meter: Meter
    let onClose: () -> Void

    @StateObject private var ui = StoragePanelUIState()

    private var breakdown: StorageBreakdown { meter.storageBreakdown }

    private var selectedBytes: Int64 {
        breakdown.selectedBytes(ui.selectedCategories)
    }

    private var compressibleSelection: Set<StorageCategory> {
        ui.selectedCategories.intersection([.air, .trafficApps, .trafficHosts])
    }

    private var diskPercentText: String {
        guard breakdown.volumeTotalBytes > 0, breakdown.totalBytes > 0 else { return "0%" }
        let pct = (Double(breakdown.totalBytes) / Double(breakdown.volumeTotalBytes)) * 100.0
        if pct < 0.01 { return "< 0.01%" }
        return String(format: "%.2f%%", pct)
    }

    private var diskFraction: Double {
        guard breakdown.volumeTotalBytes > 0, breakdown.totalBytes > 0 else { return 0 }
        return min(1.0, max(0.012, Double(breakdown.totalBytes) / Double(breakdown.volumeTotalBytes)))
    }

    var body: some View {
        let _ = meter.language
        VStack(alignment: .leading, spacing: 0) {
            StoragePanelHeader(title: L10n.t("历史存储", "History Storage"),
                               subtitle: L10n.t("管理空气质量与流量历史数据库占用", "Manage air quality and traffic history database usage"),
                               busy: meter.storageBusy, refresh: meter.refreshStorageBreakdown, onClose: onClose)
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 12)

            Divider().opacity(0.45)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 14) {
                    donutHeaderSection
                    categoryListCard
                    maintenanceCard
                    limitCard
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .frame(height: 556)

            if !meter.storageStatusMessage.isEmpty {
                Divider().opacity(0.4)
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.accentColor)
                    Text(meter.storageStatusMessage)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button {
                        meter.storageStatusMessage = ""
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color.accentColor.opacity(0.10))
            }
        }
        .modifier(StoragePanelSurface())
        .onAppear { meter.refreshStorageBreakdown() }
        .alert(
            L10n.t("确认降低最大存储上限？", "Lower Maximum Storage Limit?"),
            isPresented: Binding(
                get: { ui.pendingLimit != nil },
                set: { if !$0 { ui.pendingLimit = nil } }
            )
        ) {
            Button(L10n.t("取消", "Cancel"), role: .cancel) { ui.pendingLimit = nil }
            Button(L10n.t("确认并开始清理", "Confirm & Prune"), role: .destructive) {
                if let target = ui.pendingLimit {
                    ui.pendingLimit = nil
                    meter.storageLimit = target
                }
            }
        } message: {
            Text(limitConfirmMessage)
        }
        .alert(
            L10n.t("确认清理历史数据？", "Clean Selected History?"),
            isPresented: $ui.confirmClean
        ) {
            Button(L10n.t("取消", "Cancel"), role: .cancel) {}
            Button(L10n.t("确认清理", "Clean"), role: .destructive) {
                let cats = ui.selectedCategories
                let range = ui.cleanRange
                Task { await meter.cleanStorage(categories: cats, range: range) }
            }
        } message: {
            Text(cleanConfirmMessage)
        }
        .alert(
            L10n.t("确认压缩历史数据？", "Compress Selected History?"),
            isPresented: $ui.confirmCompress
        ) {
            Button(L10n.t("取消", "Cancel"), role: .cancel) {}
            Button(L10n.t("确认压缩", "Compress")) {
                let cats = compressibleSelection
                let range = ui.compressRange
                Task { await meter.compressStorage(categories: cats, range: range) }
            }
        } message: {
            Text(compressConfirmMessage)
        }
    }

    private var donutHeaderSection: some View {
        VStack(spacing: 10) {
            StorageDonutChart(
                breakdown: breakdown,
                selected: ui.selectedCategories
            )
            .frame(width: 132, height: 132)
            .padding(.top, 2)

            VStack(spacing: 5) {
                Text(L10n.t("存储占用", "Storage Usage"))
                    .font(.system(size: 14, weight: .semibold))
                Text(
                    L10n.t(
                        "Skylight 占用了本机磁盘的 \(diskPercentText) · 共 \(formatCount(breakdown.totalRows)) 条记录",
                        "Skylight uses \(diskPercentText) of device storage · \(formatCount(breakdown.totalRows)) records"
                    )
                )
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .monospacedDigit()

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.09))
                        if diskFraction > 0 {
                            Capsule()
                                .fill(Color.accentColor)
                                .frame(width: max(6, geo.size.width * diskFraction))
                        }
                    }
                }
                .frame(width: 220, height: 4)
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }

    private var categoryListCard: some View {
        StorageCategoryList(breakdown: breakdown, categories: StorageCategory.allCases, selected: $ui.selectedCategories)
    }

    private var maintenanceCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Clean section
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Label(L10n.t("按时间范围清理", "Clean by Time Range"), systemImage: "trash")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(L10n.t("已选 \(ui.selectedCategories.count)/4 项", "\(ui.selectedCategories.count)/4 selected"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                rangePillBar(
                    items: StorageCleanRange.allCases,
                    selection: $ui.cleanRange,
                    label: { $0.title }
                )

                Button {
                    ui.confirmClean = true
                } label: {
                    HStack(spacing: 6) {
                        Spacer()
                        Text(cleanButtonTitle)
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                    }
                    .padding(.vertical, 9)
                    .foregroundStyle(.white)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(ui.selectedCategories.isEmpty || meter.storageBusy
                                  ? Color.secondary.opacity(0.35)
                                  : (ui.cleanRange == .all ? Color.red.opacity(0.88) : Color.accentColor))
                    )
                }
                .buttonStyle(.plain)
                .disabled(ui.selectedCategories.isEmpty || meter.storageBusy)
            }

            Divider().opacity(0.4)

            // Compress section
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Label(L10n.t("压缩历史数据", "Compress History Data"), systemImage: "archivebox")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(L10n.t("保留趋势并减小体积", "Keep trends, reduce size"))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                rangePillBar(
                    items: StorageCompressRange.allCases,
                    selection: $ui.compressRange,
                    label: { $0.title }
                )

                Button {
                    ui.confirmCompress = true
                } label: {
                    HStack(spacing: 6) {
                        Spacer()
                        Image(systemName: "arrow.down.right.and.arrow.up.left")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(
                            L10n.t(
                                "压缩 \(ui.compressRange.title) 的选中数据",
                                "Compress Selected Data (\(ui.compressRange.title))"
                            )
                        )
                        .font(.system(size: 12.5, weight: .semibold))
                        Spacer()
                    }
                    .padding(.vertical, 8.5)
                    .foregroundStyle(compressibleSelection.isEmpty || meter.storageBusy ? Color.secondary : Color.accentColor)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.accentColor.opacity(compressibleSelection.isEmpty || meter.storageBusy ? 0.06 : 0.14))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.accentColor.opacity(compressibleSelection.isEmpty || meter.storageBusy ? 0.12 : 0.28), lineWidth: 0.8)
                    )
                }
                .buttonStyle(.plain)
                .disabled(compressibleSelection.isEmpty || meter.storageBusy)

                Text(
                    L10n.t(
                        "压缩方式：将所选时间点前的空气质量 5 分钟明细按 1 小时汇总（完整保留加权均值、最低/最高值与采样数）；将流量 1 分钟应用统计合并为 1 小时，并将零散 CDN 站点按主域名按天合并（完整保留总流量），随后执行数据库空间回收（VACUUM）。提醒记录不参与压缩。该操作不可逆，适合长期保留趋势并显著降低空间占用。",
                        "How compression works: Air quality 5-minute buckets before the cutoff are aggregated into 1-hour buckets (preserving exact weighted average, min, max, and sample count). Traffic 1-minute app buckets are rolled up into 1-hour buckets, and fragmented CDN host rows are merged daily by canonical domain (preserving exact totals), followed by SQLite VACUUM. Alert logs are not compressed. This action is irreversible."
                    )
                )
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .lineSpacing(2.2)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.75)
        )
    }

    private var limitCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.t("最大存储上限", "MAXIMUM STORAGE SIZE"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(meter.storageLimit.title)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(meter.storageLimit == .unlimited ? Color.secondary : Color.accentColor)
            }

            StorageLimitSlider(
                selection: Binding(
                    get: { meter.storageLimit },
                    set: { next in
                        if let maxBytes = next.maxBytes, meter.storageBytes > maxBytes {
                            ui.pendingLimit = next
                        } else {
                            meter.storageLimit = next
                        }
                    }
                ),
                isBusy: meter.storageBusy
            )
            .disabled(meter.storageBusy)

            Text(
                L10n.t(
                    "当历史总占用超出上限时，将自动从最早的记录开始分批清理并回收空间，直至占用降至上限的 85% 以下。设为「无限制」则不自动清理。",
                    "When total history size exceeds this limit, Skylight automatically removes the oldest records in batches and compacts the database until usage drops below 85% of the limit. Choose No Limit to disable automatic cleanup."
                )
            )
            .font(.system(size: 10.5))
            .foregroundStyle(.secondary)
            .lineSpacing(2.2)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.75)
        )
    }

    private func rangePillBar<T: Identifiable & Equatable>(
        items: [T],
        selection: Binding<T>,
        label: @escaping (T) -> String
    ) -> some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let active = selection.wrappedValue == item
                Button {
                    selection.wrappedValue = item
                } label: {
                    Text(label(item))
                        .font(.system(size: 11.5, weight: active ? .semibold : .medium))
                        .foregroundStyle(active ? Color.primary : Color.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5.5)
                        .background(
                            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                .fill(active ? Color(nsColor: .controlBackgroundColor).opacity(0.92) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                .strokeBorder(Color.primary.opacity(active ? 0.12 : 0), lineWidth: 0.7)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                .fill(Color.primary.opacity(0.055))
        )
    }

    private var cleanButtonTitle: String {
        if ui.cleanRange == .all {
            let size = HistoryMaintenance.formatBytes(selectedBytes)
            return L10n.t("清理选中全部数据（\(size)）", "Clear All Selected (\(size))")
        }
        return L10n.t("清理 \(ui.cleanRange.title) 的选中数据", "Clean Selected (\(ui.cleanRange.title))")
    }

    private var cleanConfirmMessage: String {
        let names = StorageCategory.allCases
            .filter { ui.selectedCategories.contains($0) }
            .map(\.title)
            .joined(separator: L10n.t("、", ", "))
        if ui.cleanRange == .all {
            return L10n.t(
                "将永久删除「\(names)」中的全部历史记录并回收空间，该操作无法撤销。",
                "Permanently delete all history in \(names) and compact database files. This cannot be undone."
            )
        }
        return L10n.t(
            "将永久删除「\(names)」中 \(ui.cleanRange.title) 的历史记录并回收空间，该操作无法撤销。",
            "Permanently delete records (\(ui.cleanRange.title)) in \(names) and compact database files. This cannot be undone."
        )
    }

    private var limitConfirmMessage: String {
        let targetTitle = ui.pendingLimit?.title ?? ""
        let currentText = HistoryMaintenance.formatBytes(meter.storageBytes)
        return L10n.t(
            "当前历史总占用（\(currentText)）已超出新的上限（\(targetTitle)）。确认后将立即从最早的记录开始分批清理并回收空间，直至降至上限的 85% 以下。",
            "Current usage (\(currentText)) already exceeds \(targetTitle). Confirming will immediately prune the oldest records and compact the database until usage drops below 85% of the limit."
        )
    }

    private var compressConfirmMessage: String {
        let names = StorageCategory.allCases
            .filter { compressibleSelection.contains($0) }
            .map(\.title)
            .joined(separator: L10n.t("、", ", "))
        return L10n.t(
            "将对「\(names)」中 \(ui.compressRange.title) 的明细记录进行按小时/按天合并压缩并回收磁盘空间，保留统计趋势，操作不可逆。",
            "Roll up granular records (\(ui.compressRange.title)) in \(names) into hourly/daily aggregates and compact database files. Statistical totals are preserved; this cannot be undone."
        )
    }

    private static let countFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter
    }()

    private func formatCount(_ count: Int64) -> String {
        Self.countFormatter.string(from: NSNumber(value: max(0, count))) ?? "\(count)"
    }

    static func color(for category: StorageCategory) -> Color {
        switch category {
        case .air: return Color(red: 0.14, green: 0.72, blue: 0.56)
        case .trafficApps: return Color(red: 0.20, green: 0.55, blue: 0.96)
        case .trafficHosts: return Color(red: 0.95, green: 0.58, blue: 0.16)
        case .trafficAlerts: return Color(red: 0.65, green: 0.42, blue: 0.94)
        }
    }
}

struct StoragePanelSurface: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(width: 476)
            .background {
                ZStack {
                    PanelBackdrop()
                    Color(nsColor: .windowBackgroundColor).opacity(0.48)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.85)
            )
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct StoragePanelHeader: View {
    let title: String
    let subtitle: String
    let busy: Bool
    let refresh: (() -> Void)?
    let onClose: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if busy {
                ProgressView()
                    .controlSize(.small)
                    .padding(.trailing, 4)
            } else if let refresh {
                Button {
                    refresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.primary.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .help(L10n.t("刷新存储统计", "Refresh storage usage"))
            }
            TrafficLightCloseCircleButton(action: onClose)
        }
        .overlay(WindowGrip().padding(.trailing, 72))
    }
}

struct StorageCheckmark: View {
    let isSelected: Bool
    let tint: Color
    var body: some View {
        ZStack {
            Circle()
                .fill(isSelected ? tint : Color.clear)
                .frame(width: 20, height: 20)
            Circle()
                .strokeBorder(isSelected ? tint : Color.secondary.opacity(0.45), lineWidth: 1.5)
                .frame(width: 20, height: 20)
            if isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
    }
}

struct StorageCategoryList: View {
    let breakdown: StorageBreakdown
    let categories: [StorageCategory]
    @Binding var selected: Set<StorageCategory>

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(categories.enumerated()), id: \.element.id) { idx, category in
                categoryRow(category)
                if idx < categories.count - 1 {
                    Divider().opacity(0.35).padding(.leading, 40)
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.75)
        )
    }

    private func categoryRow(_ category: StorageCategory) -> some View {
        let isSelected = selected.contains(category)
        let bytes = breakdown.bytes(for: category)
        let rows = breakdown.rows(for: category)
        let pct = breakdown.totalBytes > 0 ? (Double(bytes) / Double(breakdown.totalBytes)) * 100.0 : 0.0
        let tint = HistoryStorageView.color(for: category)

        return Button {
            if isSelected {
                selected.remove(category)
            } else {
                selected.insert(category)
            }
        } label: {
            HStack(spacing: 10) {
                StorageCheckmark(isSelected: isSelected, tint: tint)
                VStack(alignment: .leading, spacing: 1.5) {
                    HStack(spacing: 6) {
                        Text(category.title)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.primary)
                        Text(String(format: "%.1f%%", pct))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Text(L10n.t("\(rows.formatted()) 条记录", "\(rows.formatted()) records"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }

                Spacer(minLength: 8)

                Text(HistoryMaintenance.formatBytes(bytes))
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct StorageDonutChart: View {
    let breakdown: StorageBreakdown
    let selected: Set<StorageCategory>
    @ObservedObject private var l10n = L10n.shared

    private struct Slice: Identifiable {
        let category: StorageCategory
        let start: Double
        let end: Double
        let active: Bool
        var id: StorageCategory { category }
    }

    private var slices: [Slice] {
        let items = StorageCategory.allCases
            .map { ($0, Double(breakdown.bytes(for: $0))) }
            .filter { $0.1 > 0 }
        let total = items.reduce(0.0) { $0 + $1.1 }
        guard total > 0 else { return [] }
        let gap = items.count > 1 ? 0.008 : 0.0
        // Enforce a minimal visual floor before normalizing so tiny slices never produce start >= end or overlap.
        let minVisual = items.count > 1 ? 0.018 : 1.0
        let rawWeights = items.map { max(minVisual, $0.1 / total) }
        let weightSum = rawWeights.reduce(0.0, +)
        var cursor = 0.0
        var result: [Slice] = []
        for (idx, item) in items.enumerated() {
            let frac = rawWeights[idx] / weightSum
            let segStart = cursor + gap / 2
            let segEnd = max(segStart + 0.002, cursor + frac - gap / 2)
            result.append(Slice(category: item.0, start: segStart, end: min(1.0, segEnd), active: selected.contains(item.0)))
            cursor += frac
        }
        return result
    }

    var body: some View {
        let _ = l10n.language
        let centerBytes = selected.count == StorageCategory.allCases.count
            ? breakdown.totalBytes
            : breakdown.selectedBytes(selected)
        let centerCaption = selected.count == StorageCategory.allCases.count
            ? L10n.t("总占用", "Total")
            : L10n.t("已选", "Selected")

        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.08), lineWidth: 22)

            ForEach(slices) { slice in
                Circle()
                    .trim(from: slice.start, to: slice.end)
                    .stroke(
                        HistoryStorageView.color(for: slice.category)
                            .opacity(slice.active ? 1.0 : 0.22),
                        style: StrokeStyle(lineWidth: 22, lineCap: .butt)
                    )
                    .rotationEffect(.degrees(-90))
            }

            VStack(spacing: 1) {
                Text(HistoryMaintenance.formatBytes(centerBytes))
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(centerCaption)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 18)
        }
        .padding(11)
        .animation(.easeInOut(duration: 0.18), value: selected)
    }
}

private struct StorageLimitSlider: View {
    @Binding var selection: StorageLimitOption
    var isBusy = false
    @ObservedObject private var l10n = L10n.shared
    @StateObject private var drag = StorageSliderDragState()

    private let options = StorageLimitOption.allCases

    private var activeIndex: Int {
        drag.dragIndex ?? selection.rawValue
    }

    var body: some View {
        let _ = l10n.language
        VStack(spacing: 6) {
            GeometryReader { geo in
                let count = max(2, options.count)
                let pad: CGFloat = 11
                let usable = max(1, geo.size.width - pad * 2)
                let step = usable / CGFloat(count - 1)
                let thumbX = pad + CGFloat(activeIndex) * step

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.12))
                        .frame(height: 4)
                        .padding(.horizontal, pad)

                    Capsule()
                        .fill(Color.accentColor)
                        .frame(width: max(0, thumbX - pad), height: 4)
                        .padding(.leading, pad)

                    ForEach(0..<count, id: \.self) { idx in
                        Circle()
                            .fill(idx <= activeIndex ? Color.accentColor : Color.primary.opacity(0.24))
                            .frame(width: 6, height: 6)
                            .position(x: pad + CGFloat(idx) * step, y: geo.size.height / 2)
                    }

                    Circle()
                        .fill(Color.white)
                        .frame(width: 20, height: 20)
                        .shadow(color: .black.opacity(0.18), radius: 2.5, y: 1)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.6)
                        )
                        .position(x: thumbX, y: geo.size.height / 2)
                }
                .contentShape(Rectangle())
                .highPriorityGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let raw = (value.location.x - pad) / step
                            let idx = min(count - 1, max(0, Int(raw.rounded())))
                            drag.dragIndex = idx
                        }
                        .onEnded { value in
                            let raw = (value.location.x - pad) / step
                            let idx = min(count - 1, max(0, Int(raw.rounded())))
                            drag.dragIndex = nil
                            if let opt = StorageLimitOption(rawValue: idx), opt != selection {
                                selection = opt
                            }
                        }
                )
            }
            .frame(height: 24)
            .onChange(of: isBusy) { busy in
                if busy { drag.dragIndex = nil }
            }
            .onDisappear { drag.dragIndex = nil }

            GeometryReader { geo in
                let count = max(2, options.count)
                let pad: CGFloat = 11
                let usable = max(1, geo.size.width - pad * 2)
                let step = usable / CGFloat(count - 1)

                ZStack {
                    ForEach(Array(options.enumerated()), id: \.element.id) { idx, option in
                        let dotX = pad + CGFloat(idx) * step
                        let clampedX = min(geo.size.width - 26, max(26, dotX))
                        Button {
                            if option != selection {
                                selection = option
                            }
                        } label: {
                            Text(option.title)
                                .font(.system(size: 10.5, weight: idx == activeIndex ? .semibold : .regular))
                                .foregroundStyle(idx == activeIndex ? Color.primary : Color.secondary)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .buttonStyle(.plain)
                        .position(x: clampedX, y: geo.size.height / 2)
                    }
                }
            }
            .frame(height: 16)
        }
    }
}
