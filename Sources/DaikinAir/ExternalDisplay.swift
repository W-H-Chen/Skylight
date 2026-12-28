import AppKit
import Combine
import CoreGraphics
import SwiftUI

struct DisplaySnapshot: Equatable {
    struct Screen: Equatable {
        let id: CGDirectDisplayID
        let builtIn: Bool
        let active: Bool
        var asleep = false
        var mirrored = false
        var usable: Bool { active && !asleep && !mirrored }
    }
    struct Pair: Equatable {
        let panel: CGDirectDisplayID
        let external: CGDirectDisplayID
    }

    let screens: [Screen]
    var panel: Screen? { screens.first(where: \.builtIn) }
    var candidate: Pair? {
        guard let panel, panel.usable, !screens.contains(where: \.mirrored),
              let external = screens.first(where: { !$0.builtIn && $0.usable }) else { return nil }
        return Pair(panel: panel.id, external: external.id)
    }
    func matches(_ pair: Pair, requireAwake: Bool) -> Bool {
        guard panel?.active != true, !screens.contains(where: { $0.id == pair.panel && $0.active }) else { return false }
        return screens.contains { $0.id == pair.external && !$0.builtIn && !$0.mirrored &&
            ($0.usable || (!requireAwake && $0.asleep)) }
    }

    static func current() -> Self? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 32)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success,
              count > 0, count < ids.count else { return nil }
        return Self(screens: ids.prefix(Int(count)).map { id in
            Screen(id: id, builtIn: CGDisplayIsBuiltin(id) != 0, active: CGDisplayIsActive(id) != 0,
                   asleep: CGDisplayIsAsleep(id) != 0, mirrored: CGDisplayIsInMirrorSet(id) != 0)
        })
    }
}

/// Only the built-in panel ID captured before the transaction can be changed.
/// Do not write permanent arrangements, change brightness, or touch pmset.
@MainActor
enum DisplayTransaction {
    private typealias Configure = @convention(c) (CGDisplayConfigRef, CGDirectDisplayID, Bool) -> Int32
    private static let configure: Configure? = {
        guard let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY | RTLD_LOCAL),
              let symbol = dlsym(library, "SLSConfigureDisplayEnabled") ?? dlsym(library, "CGSConfigureDisplayEnabled") else { return nil }
        return unsafeBitCast(symbol, to: Configure.self)
    }()
    static var available: Bool { configure != nil }
    static func set(_ pair: DisplaySnapshot.Pair, enabled: Bool) -> Bool {
        guard let configure, pair.panel != pair.external, pair.panel != kCGNullDirectDisplay else { return false }
        if !enabled && DisplaySnapshot.current()?.candidate != pair { return false }
        // The panel may be absent from CGGetOnlineDisplayList while disabled.
        if enabled, let current = DisplaySnapshot.current(),
           current.screens.contains(where: { $0.id == pair.panel && !$0.builtIn }) { return false }
        var ref: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&ref) == .success, let ref else { return false }
        guard configure(ref, pair.panel, enabled) == CGError.success.rawValue else {
            CGCancelDisplayConfiguration(ref)
            return false
        }
        // kCGConfigureForAppOnly = 0. WindowServer can revert this when the client dies.
        return CGCompleteDisplayConfiguration(ref, CGConfigureOption(rawValue: 0)) == .success
    }
}

@MainActor
final class ExternalDisplayController: ObservableObject {
    typealias Pair = DisplaySnapshot.Pair
    enum Phase: Equatable {
        case off, preview, switching, confirming, active, restoring, failed
        var holdsPanel: Bool { self != .off && self != .preview }
    }

    @Published private(set) var phase: Phase = .off
    @Published private(set) var message = ""
    @Published private(set) var candidate: Pair?
    @Published private(set) var seconds = 0
    @Published private(set) var keepOn = false
    private var pair: Pair?
    private var deadline = 0.0
    private var attempts = 0
    private var timer: Timer?
    private var observers = Set<AnyCancellable>()
    private var panel: NSPanel?
    private var started = false
    private var committing = false

    var prepare: () -> Bool = { false }
    var canSwitch: () -> Bool = { false }
    var mustRestore: () -> Bool = { false }
    var onRestore: () -> Void = {}
    var onKeepChange: (Bool) -> Bool = { _ in false }
    var snapshot: () -> DisplaySnapshot? = DisplaySnapshot.current
    #if SKYLIGHT_TEST
    var setPanel: @MainActor (Pair, Bool) -> Bool = { _, _ in preconditionFailure("Tests must supply a simulated display driver") }
    #else
    var setPanel: @MainActor (Pair, Bool) -> Bool = DisplayTransaction.set
    #endif
    var supported: () -> Bool = { DisplayTransaction.available }
    var now: () -> Double = { ProcessInfo.processInfo.systemUptime }

    func start() {
        guard !started else { return }
        started = true
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .debounce(for: .milliseconds(250), scheduler: RunLoop.main)
            .sink { [weak self] _ in self?.check() }.store(in: &observers)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.publisher(for: NSWorkspace.sessionDidResignActiveNotification)
            .sink { [weak self] _ in Task { @MainActor in self?.stop() } }.store(in: &observers)
        for event in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification,
                      NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.publisher(for: event).sink { [weak self] _ in
                Task { @MainActor in self?.recoverOrCheck() }
            }.store(in: &observers)
        }
        DistributedNotificationCenter.default().publisher(for: Notification.Name("com.apple.screenIsLocked"))
            .sink { [weak self] _ in
                Task { @MainActor in self?.setKeepOn(false) }
            }.store(in: &observers)
        NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)
            .sink { [weak self] _ in
                Task { @MainActor in
                    if ProcessInfo.processInfo.thermalState == .critical { self?.stop() }
                }
            }.store(in: &observers)
    }

    func refresh() {
        guard phase == .off else { return }
        let next = supported() ? snapshot()?.candidate : nil
        if candidate != next {
            candidate = next
            if next == nil { message = "" }
        }
    }

    func begin() {
        #if !SKYLIGHT_TEST
        guard started else { return }
        #endif
        guard phase == .off, !committing else { return }
        refresh()
        guard let candidate, canSwitch() else {
            message = L10n.t("请开盖、解锁并接入可用的扩展屏。", "Open the lid, unlock and connect an extended display.")
            return
        }
        message = ""
        pair = candidate
        phase = .preview
        countdown(30)
        // A display ID alone cannot prove that a human sees a real monitor (dummy plugs,
        // AirPlay, virtual screens). Require a click on the target before and after switching.
        if !present(on: candidate.external) {
            message = L10n.t("无法在目标外屏显示确认窗口。", "Cannot show the confirmation on the target display.")
            stop()
        }
    }

    func proceed() {
        guard phase == .preview, let pair, !committing else { return }
        guard now() < deadline, canSwitch(), snapshot()?.candidate == pair,
              windowOnExternal(pair.external) else { stop(); return }
        guard prepare() else {
            message = L10n.t("未能恢复内建屏亮度，已取消切换。", "Could not restore brightness. Switch cancelled.")
            stop()
            return
        }
        dismiss()
        phase = .switching
        countdown(15)
        committing = true
        let ok = setPanel(pair, false)
        committing = false
        if !ok {
            message = L10n.t("系统未能停用内建屏，已取消切换。", "The system could not turn off the built-in display.")
            if snapshot()?.panel?.active == true { finish() } else { stop() }
        }
    }

    func confirm() {
        guard phase == .confirming, let pair else { return }
        guard now() < deadline, canSwitch(), windowOnExternal(pair.external),
              snapshot()?.matches(pair, requireAwake: true) == true else { stop(); return }
        dismiss()
        phase = .active
        schedule(every: 5)
    }

    func setKeepOn(_ value: Bool) {
        guard value != keepOn else { return }
        if value {
            guard phase == .active, let pair, canSwitch(),
                  snapshot()?.matches(pair, requireAwake: true) == true else {
                message = L10n.t("未能保持外屏常亮，请检查锁屏模式和显示器连接。", "Could not keep the display on. Check lock mode and the connection.")
                return
            }
            message = ""
        }
        keepOn = value
        if !onKeepChange(value) && value {
            keepOn = false
            _ = onKeepChange(false)
            message = L10n.t("未能保持外屏常亮，请检查锁屏策略。", "Could not keep the display on. Check the lock policy.")
        }
    }

    func check() {
        guard !committing else { return }
        guard let pair else { refresh(); return }
        let state = snapshot()
        if phase == .preview || phase == .switching || phase == .confirming {
            seconds = max(0, Int(ceil(deadline - now())))
            guard seconds > 0, canSwitch() else { stop(); return }
        }
        switch phase {
        case .preview:
            if state?.candidate != pair || !windowOnExternal(pair.external) { stop() }
        case .switching:
            if state?.matches(pair, requireAwake: true) == true {
                phase = .confirming
                if !present(on: pair.external) { stop() }
            } else if seconds <= 12 {
                message = L10n.t("未能确认外屏独立工作，已请求恢复。", "External-only mode could not be verified. Restoration requested.")
                stop()
            }
        case .confirming, .active:
            if mustRestore() || state?.matches(pair, requireAwake: phase == .confirming) != true {
                stop()
            } else if keepOn && (!canSwitch() || state?.matches(pair, requireAwake: true) != true) {
                setKeepOn(false)
            }
        case .restoring, .failed:
            if state?.panel?.active == true { finish() }
            else if phase == .restoring && now() >= deadline { restore() }
        case .off: break
        }
    }

    func recoverOrCheck() {
        if phase == .failed { stop() } else { check() }
    }

    func lidClosed() {
        if phase != .failed { stop() }
    }

    func stop() {
        guard phase != .off, !committing else { return }
        dismiss()
        setKeepOn(false)
        if phase == .preview { finish(); return }
        guard phase != .restoring else { return }
        // A successful commit can precede its display notifications. If cancelled during
        // that interval, don't treat a cached pre-switch snapshot as proof of restoration.
        let unsettled = phase == .switching
        attempts = 0
        phase = .restoring
        restore(force: unsettled)
    }

    private func restore(force: Bool = false) {
        guard let pair else { return }
        if !force && snapshot()?.panel?.active == true { finish(); return }
        guard attempts < 3 else {
            phase = .failed
            timer?.invalidate()
            timer = nil
            return
        }
        attempts += 1
        committing = true
        _ = setPanel(pair, true)
        committing = false
        deadline = now() + 1
        schedule(every: 1)
    }

    private func finish() {
        timer?.invalidate()
        timer = nil
        pair = nil
        if phase == .restoring || phase == .failed { onRestore() }
        phase = .off
        refresh()
    }

    func shutdown() {
        observers.removeAll()
        stop()
        timer?.invalidate()
        timer = nil
    }

    private func countdown(_ duration: Int) {
        seconds = duration
        deadline = now() + Double(duration)
        schedule(every: 1)
    }

    private func schedule(every interval: TimeInterval) {
        timer?.invalidate()
        guard started else { return }
        let next = Timer(fire: Date().addingTimeInterval(interval), interval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        next.tolerance = interval == 1 ? 0.05 : 0.75
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    private func windowOnExternal(_ id: CGDirectDisplayID) -> Bool {
        !started || (panel?.isVisible == true && panel?.screen?.displayIDForAwake == id)
    }

    private func present(on id: CGDirectDisplayID) -> Bool {
        guard started else { return true }
        guard let screen = NSScreen.screens.first(where: { $0.displayIDForAwake == id }) else { return false }
        let view = NSHostingView(rootView: DisplayConfirmation(controller: self, name: screen.localizedName))
        let size = view.fittingSize
        let frame = screen.visibleFrame
        guard frame.width >= size.width, frame.height >= size.height else { return false }
        let rect = NSRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2,
                          width: size.width, height: size.height)
        let window = NSPanel(contentRect: rect, styleMask: [.titled, .fullSizeContentView],
                             backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovable = false
        window.hidesOnDeactivate = false
        window.level = .floating
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.contentView = view
        window.setFrame(rect, display: true)
        panel = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        return true
    }

    private func dismiss() {
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
    }
}

private extension NSScreen {
    var displayIDForAwake: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

struct DisplayConfirmation: View {
    @ObservedObject var controller: ExternalDisplayController
    let name: String
    var body: some View {
        let preview = controller.phase == .preview
        VStack(spacing: 14) {
            Image(systemName: "display").font(.system(size: 32)).foregroundStyle(Color.accentColor)
            Text(preview ? L10n.t("在此外屏上继续？", "Continue on this display?")
                         : L10n.t("保留仅外屏模式？", "Keep this display setup?")).font(.headline)
            Text(name).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
            Text(preview
                 ? L10n.t("将停用内建屏。切换后请在 15 秒内确认，否则会尝试恢复。", "The built-in display will turn off. Confirm within 15 seconds or Skylight will try to restore it.")
                 : L10n.t("如果画面正常，请确认。超时将尝试恢复内建屏。", "Confirm if the image looks right. Otherwise Skylight will try to restore the built-in display."))
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(preview ? L10n.t("取消", "Cancel") : L10n.t("恢复", "Restore")) { controller.stop() }
                    .keyboardShortcut(.cancelAction)
                Text("\(controller.seconds) s").monospacedDigit().foregroundStyle(.secondary).frame(width: 45)
                Button(preview ? L10n.t("停用内建屏", "Turn Off Built-in") : L10n.t("保留", "Keep")) {
                    if preview { controller.proceed() } else { controller.confirm() }
                }.buttonStyle(.borderedProminent)
            }
        }
        .padding(24).frame(width: 360)
    }
}
