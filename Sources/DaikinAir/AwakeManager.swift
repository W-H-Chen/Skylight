import AppKit
import ServiceManagement
import UserNotifications
import ApplicationServices
import Carbon.HIToolbox
import Combine
import CoreGraphics
import Darwin
import Foundation
import IOKit
import IOKit.ps
import IOKit.hidsystem
import IOKit.pwr_mgt

enum AwakeIdleTimeUnit: String, Codable, CaseIterable, Identifiable {
    case seconds, minutes, hours

    var id: Self { self }
    var title: String {
        switch self {
        case .seconds: return L10n.t("秒", "s")
        case .minutes: return L10n.t("分", "m")
        case .hours: return L10n.t("时", "h")
        }
    }

    var multiplier: Int {
        switch self {
        case .seconds: return 1
        case .minutes: return 60
        case .hours: return 3600
        }
    }
}

enum AwakeShortcutMode: String, Codable, CaseIterable, Identifiable {
    case capsLock
    case custom

    var id: Self { self }

    var title: String {
        switch self {
        case .capsLock: return "Caps Lock"
        case .custom: return L10n.t("自定义", "Custom")
        }
    }
}

enum AwakeLEDState: Equatable {
    case off
    case active
    case warning
    case error
}

enum AwakeTimerPreset: String, Codable, CaseIterable, Identifiable {
    case off
    case min15
    case min30
    case hour1
    case hour2
    case hour4
    case hour8
    case custom

    var id: Self { self }

    var title: String {
        switch self {
        case .off: return L10n.t("关闭", "Off")
        case .min15: return "15m"
        case .min30: return "30m"
        case .hour1: return "1h"
        case .hour2: return "2h"
        case .hour4: return "4h"
        case .hour8: return "8h"
        case .custom: return L10n.t("自定义", "Custom")
        }
    }

    var durationSeconds: Int? {
        switch self {
        case .off: return nil
        case .min15: return 15 * 60
        case .min30: return 30 * 60
        case .hour1: return 60 * 60
        case .hour2: return 2 * 60 * 60
        case .hour4: return 4 * 60 * 60
        case .hour8: return 8 * 60 * 60
        case .custom: return nil
        }
    }
}

struct HotkeyBinding: Codable, Equatable {
    let keyCode: UInt32
    let carbonModifiers: UInt32
    let displayString: String

    static func from(event: NSEvent) -> HotkeyBinding? {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        var carbonMods: UInt32 = 0
        var symbols = ""
        if flags.contains(.control) {
            carbonMods |= UInt32(controlKey)
            symbols += "⌃"
        }
        if flags.contains(.option) {
            carbonMods |= UInt32(optionKey)
            symbols += "⌥"
        }
        if flags.contains(.shift) {
            carbonMods |= UInt32(shiftKey)
            symbols += "⇧"
        }
        if flags.contains(.command) {
            carbonMods |= UInt32(cmdKey)
            symbols += "⌘"
        }

        let code = UInt32(event.keyCode)
        let hasPrimaryModifier = flags.contains(.control) || flags.contains(.option) || flags.contains(.command)
        let isFunctionKey = Self.functionKeyCodes.contains(code)
        // Require at least one primary modifier (or Shift+F-key / F-key) to avoid hijacking normal typing.
        guard hasPrimaryModifier || isFunctionKey else { return nil }
        guard let keyName = Self.keyName(for: code, fallback: event.charactersIgnoringModifiers) else {
            return nil
        }
        return HotkeyBinding(keyCode: code, carbonModifiers: carbonMods, displayString: symbols + keyName)
    }

    private static let functionKeyCodes: Set<UInt32> = [
        122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111
    ]

    private static func keyName(for keyCode: UInt32, fallback: String?) -> String? {
        let fixed: [UInt32: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
            8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
            16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6",
            23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
            30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 36: "↩",
            37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",",
            44: "/", 45: "N", 46: "M", 47: ".", 48: "⇥", 49: "Space", 50: "`",
            51: "⌫", 53: "⎋",
            96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9",
            103: "F11", 109: "F10", 111: "F12", 118: "F4", 120: "F2", 122: "F1",
            123: "←", 124: "→", 125: "↓", 126: "↑"
        ]
        if let mapped = fixed[keyCode] { return mapped }
        if let ch = fallback?.trimmingCharacters(in: .whitespacesAndNewlines), !ch.isEmpty {
            return ch.uppercased()
        }
        return nil
    }
}

// MARK: - Concurrent Non-Deadlocking Process Runner with Timeout

private final class AwakeOutputBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()
    private let limit: Int
    private(set) var overflow = false

    init(limit: Int) { self.limit = limit }

    func append(_ chunk: Data) {
        lock.lock()
        defer { lock.unlock() }
        guard chunk.count <= limit - data.count else { overflow = true; return }
        data.append(chunk)
    }

    func string() -> String {
        lock.lock()
        defer { lock.unlock() }
        return String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}

enum AwakeCommandRunner {
    struct Output {
        let status: Int32
        let stdout: String
        let stderr: String
    }

    nonisolated static func run(_ executable: String, _ arguments: [String], timeout: TimeInterval? = 10, limit: Int = .max) -> Output {
        let process = Process()
        let outPipe = Pipe()
        let errPipe = Pipe()
        let outBuffer = AwakeOutputBuffer(limit: limit)
        let errBuffer = AwakeOutputBuffer(limit: limit)
        let drainGroup = DispatchGroup()
        let termSemaphore = DispatchSemaphore(value: 0)

        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.terminationHandler = { _ in
            termSemaphore.signal()
        }

        drain(outPipe.fileHandleForReading, into: outBuffer, group: drainGroup)
        drain(errPipe.fileHandleForReading, into: errBuffer, group: drainGroup)

        do {
            try process.run()
        } catch {
            try? outPipe.fileHandleForWriting.close()
            try? errPipe.fileHandleForWriting.close()
            drainGroup.wait()
            return Output(status: -1, stdout: "", stderr: error.localizedDescription)
        }

        if let timeout {
            if termSemaphore.wait(timeout: .now() + timeout) == .timedOut {
                process.terminate()
                if termSemaphore.wait(timeout: .now() + 2) == .timedOut {
                    kill(process.processIdentifier, SIGKILL)
                    termSemaphore.wait()
                }
                _ = drainGroup.wait(timeout: .now() + 1)
                let partialErr = errBuffer.string()
                return Output(
                    status: -2,
                    stdout: outBuffer.string(),
                    stderr: partialErr.isEmpty ? "timeout after \(Int(timeout))s" : partialErr
                )
            }
        } else {
            termSemaphore.wait()
        }
        drainGroup.wait()
        if outBuffer.overflow || errBuffer.overflow {
            return Output(status: -3, stdout: "", stderr: "output too large")
        }
        return Output(
            status: process.terminationStatus,
            stdout: outBuffer.string(),
            stderr: errBuffer.string()
        )
    }

    nonisolated private static func drain(
        _ handle: FileHandle,
        into buffer: AwakeOutputBuffer,
        group: DispatchGroup
    ) {
        group.enter()
        DispatchQueue.global(qos: .utility).async {
            defer { group.leave() }
            buffer.append(handle.readDataToEndOfFile())
        }
    }
}

// MARK: - Hardware Caps Lock IOKit Reader & Serialized Confirmed Controller

private enum HardwareCapsLockHID {
    nonisolated static func openConnection() -> io_connect_t? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connection) == KERN_SUCCESS else {
            return nil
        }
        return connection
    }

    nonisolated static func readState(connection: io_connect_t) -> Bool? {
        var state = false
        guard IOHIDGetModifierLockState(connection, Int32(kIOHIDCapsLockState), &state) == KERN_SUCCESS else {
            return nil
        }
        return state
    }

    nonisolated static func setState(_ state: Bool, connection: io_connect_t) -> Bool {
        IOHIDSetModifierLockState(connection, Int32(kIOHIDCapsLockState), state) == KERN_SUCCESS
    }
}

private final class SystemCapsLockReader: @unchecked Sendable {
    private let lock = NSLock()
    private var connection: io_connect_t = 0

    deinit {
        if connection != 0 {
            IOServiceClose(connection)
        }
    }

    func currentState() -> Bool? {
        lock.lock()
        defer { lock.unlock() }

        if connection == 0 {
            connection = HardwareCapsLockHID.openConnection() ?? 0
        }
        if connection != 0, let state = HardwareCapsLockHID.readState(connection: connection) {
            return state
        }
        if connection != 0 {
            IOServiceClose(connection)
            connection = 0
        }
        if let reopened = HardwareCapsLockHID.openConnection() {
            connection = reopened
            if let state = HardwareCapsLockHID.readState(connection: connection) {
                return state
            }
        }
        return nil
    }
}

private final class CapsLockWriteCoordinator: @unchecked Sendable {
    private let queue: OperationQueue

    init() {
        let q = OperationQueue()
        q.name = "local.daikin.air.skylight.capslock-write"
        q.qualityOfService = .userInitiated
        q.maxConcurrentOperationCount = 1
        self.queue = q
    }

    /// Writes hardware Caps Lock state and confirms 3 consecutive matching reads (up to 500ms).
    nonisolated static func setConfirmed(_ target: Bool) -> Bool {
        guard let connection = HardwareCapsLockHID.openConnection() else { return false }
        defer { IOServiceClose(connection) }
        guard HardwareCapsLockHID.setState(target, connection: connection) else { return false }

        var consecutive = 0
        for attempt in 0..<25 {
            if HardwareCapsLockHID.readState(connection: connection) == target {
                consecutive += 1
                if consecutive >= 3 {
                    return true
                }
            } else {
                consecutive = 0
            }
            if attempt + 1 < 25 {
                Thread.sleep(forTimeInterval: 0.02)
            }
        }
        return HardwareCapsLockHID.readState(connection: connection) == target
    }

    func requestSet(_ target: Bool, completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        queue.addOperation {
            let ok = Self.setConfirmed(target)
            Task { @MainActor in
                completion(ok)
            }
        }
    }
}

// MARK: - Dedicated Caps Lock Event Tap (Prevent All-Caps Typing)

@MainActor
private final class DedicatedCapsLockTap {
    private static let capsLockKeyCode: Int64 = 57

    var onCapsLockFlagsEvent: (() -> Void)?
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    var isActive: Bool {
        guard let tap else { return false }
        return CGEvent.tapIsEnabled(tap: tap)
    }

    func start() -> Bool {
        if isActive { return true }
        stop()
        guard AXIsProcessTrusted() else { return false }

        let mask = (CGEventMask(1) << CGEventType.flagsChanged.rawValue)
            | (CGEventMask(1) << CGEventType.keyDown.rawValue)
            | (CGEventMask(1) << CGEventType.keyUp.rawValue)

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let instance = Unmanaged<DedicatedCapsLockTap>.fromOpaque(userInfo).takeUnretainedValue()
                let pass = MainActor.assumeIsolated { instance.handle(type: type, event: event) != nil }
                return pass ? Unmanaged.passUnretained(event) : nil
            },
            userInfo: selfPtr
        ) else {
            return false
        }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            CFMachPortInvalidate(port)
            return false
        }

        self.tap = port
        self.runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)

        guard CGEvent.tapIsEnabled(tap: port) else {
            stop()
            return false
        }
        return true
    }

    func stop() {
        if let port = tap {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        tap = nil
        runLoopSource = nil
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let port = tap {
                CGEvent.tapEnable(tap: port, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let originalFlags = event.flags
        if originalFlags.contains(.maskAlphaShift) {
            var cleaned = originalFlags
            cleaned.remove(.maskAlphaShift)
            event.flags = cleaned

            // Safety net: lowercase pre-translated ASCII A-Z when Shift is not held.
            if type == .keyDown && !cleaned.contains(.maskShift) {
                var length = 0
                var chars = [UniChar](repeating: 0, count: 4)
                event.keyboardGetUnicodeString(maxStringLength: 4, actualStringLength: &length, unicodeString: &chars)
                if length == 1, chars[0] >= 65 && chars[0] <= 90 {
                    var lower: UniChar = chars[0] + 32
                    event.keyboardSetUnicodeString(stringLength: 1, unicodeString: &lower)
                }
            }
        }

        // Suppress Caps Lock modifier-change event (matching Capsomnia) so apps and
        // input methods do not latch Caps Lock; notify our monitor directly instead.
        if type == .flagsChanged && keyCode == Self.capsLockKeyCode {
            DispatchQueue.main.async { [weak self] in
                self?.onCapsLockFlagsEvent?()
            }
            return nil
        }

        return Unmanaged.passUnretained(event)
    }

    deinit {
        MainActor.assumeIsolated { stop() }
    }
}

// MARK: - Secure Input (Password Field) Focus Monitor

private enum SecureInputDetector {
    static func isFocusedInSecureTextField() -> Bool {
        guard IsSecureEventInputEnabled() else { return false }
        guard AXIsProcessTrusted() else { return false }
        let systemWide = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focusedRef,
              CFGetTypeID(focusedRef) == AXUIElementGetTypeID() else {
            return false
        }
        let element = unsafeBitCast(focusedRef, to: AXUIElement.self)
        var subroleRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subroleRef) == .success else {
            return false
        }
        return (subroleRef as? String) == (kAXSecureTextFieldSubrole as String)
    }
}

@MainActor
private final class SecureInputFocusWatcher {
    private let onChange: () -> Void
    private var workspaceObserver: NSObjectProtocol?
    private var axObserver: AXObserver?
    private var appElement: AXUIElement?
    private var attachedPID: pid_t?

    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
    }

    deinit {
        MainActor.assumeIsolated { stop() }
    }

    func start() {
        if workspaceObserver == nil {
            workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.attachToFrontmost()
                    self?.onChange()
                }
            }
        }
        attachToFrontmost()
    }

    func stop() {
        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
            self.workspaceObserver = nil
        }
        detach()
    }

    fileprivate func notifyFocusChanged() {
        onChange()
    }

    private func attachToFrontmost() {
        guard AXIsProcessTrusted(),
              let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else {
            detach()
            return
        }
        guard attachedPID != pid || axObserver == nil else { return }

        detach()
        var created: AXObserver?
        guard AXObserverCreate(pid, secureFocusCallback, &created) == .success,
              let created else {
            return
        }
        let appEl = AXUIElementCreateApplication(pid)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        let r1 = AXObserverAddNotification(created, appEl, kAXFocusedUIElementChangedNotification as CFString, ctx)
        let r2 = AXObserverAddNotification(created, appEl, kAXFocusedWindowChangedNotification as CFString, ctx)
        guard r1 == .success || r1 == .notificationAlreadyRegistered || r2 == .success || r2 == .notificationAlreadyRegistered else {
            return
        }
        axObserver = created
        appElement = appEl
        attachedPID = pid
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
    }

    private func detach() {
        if let obs = axObserver {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(obs), .commonModes)
            if let appEl = appElement {
                AXObserverRemoveNotification(obs, appEl, kAXFocusedUIElementChangedNotification as CFString)
                AXObserverRemoveNotification(obs, appEl, kAXFocusedWindowChangedNotification as CFString)
            }
        }
        axObserver = nil
        appElement = nil
        attachedPID = nil
    }
}

private let secureFocusCallback: AXObserverCallback = { _, _, _, context in
    guard let context else { return }
    let watcher = Unmanaged<SecureInputFocusWatcher>.fromOpaque(context).takeUnretainedValue()
    DispatchQueue.main.async {
        watcher.notifyFocusChanged()
    }
}

// MARK: - Built-In Display Dimming (Closed-Lid Thermal Protection & Nonlinear Idle Fade)

@MainActor
final class BuiltInDisplayDimmer {
    private static let savedBrightnessKey = "skylightAwakeClosedLidSavedBrightness"

    private typealias GetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private let handle: UnsafeMutableRawPointer?
    private let getBrightness: GetBrightnessFn?
    private let setBrightness: SetBrightnessFn?
    private var cachedBuiltInID: CGDirectDisplayID?

    private var savedBrightness: Float?
    private var lastWrittenBrightness: Float?
    private var activeTarget: Float?
    private var targetBlack = false
    private let defaults: UserDefaults
    #if SKYLIGHT_TEST
    var readOverride: () -> Float? = { nil }
    var writeOverride: (Float) -> Bool = { _ in false }
    #endif
    private var isRestoring = false
    private var fadeTimer: Timer?

    enum Problem { case dim, restore }
    var onProblem: ((Problem?) -> Void)?
    private(set) var problem: Problem? {
        didSet { if problem != oldValue { onProblem?(problem) } }
    }
    private var retryAt = 0.0
    var now = { ProcessInfo.processInfo.systemUptime }
    var isDimmed: Bool { savedBrightness != nil }
    var applied: Bool { lastWrittenBrightness != nil && !isRestoring && problem == nil }

    private func failed(restoring: Bool) {
        cancelFadeTimer()
        activeTarget = nil
        isRestoring = false
        if !restoring && lastWrittenBrightness == nil {
            savedBrightness = nil
            defaults.removeObject(forKey: Self.savedBrightnessKey)
        }
        // Stop an unsuccessful fade on its first failed write. Never delay a
        // restore, particularly an immediate one on input, quit or display switch.
        retryAt = now() + 5
        problem = restoring ? .restore : .dim
    }

    var onBlackChanged: ((Bool) -> Void)?
    private(set) var isBlack = false {
        didSet { if oldValue != isBlack { onBlackChanged?(isBlack) } }
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        let h = dlopen(path, RTLD_LAZY | RTLD_LOCAL)
        self.handle = h
        if let h, let sym = dlsym(h, "DisplayServicesGetBrightness") {
            self.getBrightness = unsafeBitCast(sym, to: GetBrightnessFn.self)
        } else {
            self.getBrightness = nil
        }
        if let h, let sym = dlsym(h, "DisplayServicesSetBrightness") {
            self.setBrightness = unsafeBitCast(sym, to: SetBrightnessFn.self)
        } else {
            self.setBrightness = nil
        }
        #if !SKYLIGHT_TEST
        if let saved = defaults.object(forKey: Self.savedBrightnessKey) as? NSNumber {
            let val = saved.floatValue
            if val.isFinite {
                self.savedBrightness = min(max(val, 0), 1)
            }
        }
        #endif
    }

    deinit {
        MainActor.assumeIsolated {
            fadeTimer?.invalidate()
            if let handle { dlclose(handle) }
        }
    }

    /// Lowers only the built-in display to `target` (0.0...1.0), preserving the
    /// original pre-dimmed brightness across transitions (e.g. idle -> closed-lid).
    /// When `animated` is true, runs a ~0.85s perceptual cubic ease-out fade that can
    /// be interrupted immediately on user input.
    @discardableResult
    func dim(to target: Float, animated: Bool = false, preview: Bool = false) -> Bool {
        guard now() >= retryAt else { return false }
        guard target.isFinite, let base = savedBrightness ?? readBuiltInBrightness(), base.isFinite else {
            failed(restoring: false)
            return false
        }
        let clampedTarget = AwakeManager.dimTarget(base: base, target: target, preview: preview)

        let black = clampedTarget == 0 && !preview && target == 0
        // The preview can be within 0.002 of zero. Still write the final zero.
        // If already settled at (or animating toward) this exact dim target, no-op.
        if !isRestoring, targetBlack == black, let activeTarget, abs(activeTarget - clampedTarget) < 0.002, savedBrightness != nil {
            return true
        }

        let startBrightness: Float
        if savedBrightness == nil {
            let clampedCurrent = min(max(base, 0), 1)
            // Never brighten the screen if user already dimmed it below target.
            if clampedTarget > 0.001 && clampedTarget >= clampedCurrent - 0.005 {
                problem = nil
                return true
            }
            savedBrightness = clampedCurrent
            defaults.set(clampedCurrent, forKey: Self.savedBrightnessKey)
            startBrightness = clampedCurrent
        } else {
            startBrightness = lastWrittenBrightness ?? readBuiltInBrightness() ?? savedBrightness ?? clampedTarget
        }

        cancelFadeTimer()
        isRestoring = false
        activeTarget = clampedTarget
        targetBlack = black

        if !animated || abs(startBrightness - clampedTarget) < 0.005 {
            guard writeBuiltInBrightness(clampedTarget) else {
                failed(restoring: false)
                return false
            }
            problem = nil
            lastWrittenBrightness = clampedTarget
            isBlack = black
            return true
        }

        startFade(from: startBrightness, to: clampedTarget, duration: 0.85, easing: .perceptualDim) { [weak self] in
            self?.problem = nil
            self?.lastWrittenBrightness = clampedTarget
            self?.isBlack = black
        }
        return true
    }

    /// Restores the built-in display to its saved pre-dimmed brightness.
    /// Pass `animated: false` for synchronous shutdown / crash recovery.
    @discardableResult
    func restore(animated: Bool = false) -> Bool {
        guard let restoreValue = savedBrightness else {
            retryAt = 0
            problem = nil
            return true
        }
        if animated {
            if isRestoring { return true }
            let startBrightness = lastWrittenBrightness ?? readBuiltInBrightness() ?? 0
            if abs(startBrightness - restoreValue) < 0.005 {
                return finishImmediateRestore(to: restoreValue)
            }
            cancelFadeTimer()
            isRestoring = true
            activeTarget = restoreValue
            startFade(from: startBrightness, to: restoreValue, duration: 0.28, easing: .crispWake) { [weak self] in
                guard let self else { return }
                self.isRestoring = false
                self.retryAt = 0
                self.problem = nil
                self.isBlack = false
                self.savedBrightness = nil
                self.activeTarget = nil
                self.lastWrittenBrightness = nil
                self.defaults.removeObject(forKey: Self.savedBrightnessKey)
            }
            return true
        }

        return finishImmediateRestore(to: restoreValue)
    }

    private func finishImmediateRestore(to restoreValue: Float) -> Bool {
        cancelFadeTimer()
        isRestoring = false
        guard writeBuiltInBrightness(restoreValue) else {
            failed(restoring: true)
            return false
        }
        retryAt = 0
        problem = nil
        isBlack = false
        savedBrightness = nil
        activeTarget = nil
        lastWrittenBrightness = nil
        defaults.removeObject(forKey: Self.savedBrightnessKey)
        return true
    }

    private enum FadeEasing {
        /// Perceptual cubic ease-out decay: smoothly slows down near 0% where the eye is most sensitive.
        case perceptualDim
        /// Snappy quadratic ease-out wake: immediate visual responsiveness without harsh flash.
        case crispWake
    }

    private func startFade(
        from startValue: Float,
        to endValue: Float,
        duration: TimeInterval,
        easing: FadeEasing,
        completion: @escaping @MainActor @Sendable () -> Void
    ) {
        cancelFadeTimer()
        let startTime = ProcessInfo.processInfo.systemUptime
        let delta = endValue - startValue
        let stepInterval: TimeInterval = 1.0 / 45.0

        let timer = Timer(timeInterval: stepInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let elapsed = ProcessInfo.processInfo.systemUptime - startTime
                let t = min(1.0, max(0.0, elapsed / duration))
                let eased: Double
                switch easing {
                case .perceptualDim:
                    // 1 - (1 - t)^3 gives smooth perceptual step density down to 0%.
                    let inv = 1.0 - t
                    eased = 1.0 - inv * inv * inv
                case .crispWake:
                    let inv = 1.0 - t
                    eased = 1.0 - inv * inv
                }
                let value = startValue + delta * Float(eased)
                if t >= 1.0 {
                    self.cancelFadeTimer()
                    guard self.writeBuiltInBrightness(endValue) else {
                        self.failed(restoring: self.isRestoring)
                        return
                    }
                    self.lastWrittenBrightness = endValue
                    completion()
                } else if self.writeBuiltInBrightness(value) {
                    self.lastWrittenBrightness = value
                } else {
                    self.failed(restoring: self.isRestoring)
                }
            }
        }
        timer.tolerance = 0.004
        RunLoop.main.add(timer, forMode: .common)
        fadeTimer = timer
    }

    private func cancelFadeTimer() {
        fadeTimer?.invalidate()
        fadeTimer = nil
    }

    private func builtInDisplayID() -> CGDirectDisplayID? {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count) == .success else {
            return nil
        }
        return displays.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    private func readBuiltInBrightness() -> Float? {
        #if SKYLIGHT_TEST
        return readOverride()
        #else
        guard let getBrightness, let id = builtInDisplayID() else { return nil }
        cachedBuiltInID = id
        var value: Float = 0
        guard getBrightness(id, &value) == 0, value.isFinite else { return nil }
        return value
        #endif
    }

    private func writeBuiltInBrightness(_ brightness: Float) -> Bool {
        #if SKYLIGHT_TEST
        return writeOverride(brightness)
        #else
        guard let setBrightness, let id = cachedBuiltInID ?? builtInDisplayID() else { return false }
        return setBrightness(id, min(max(brightness, 0), 1)) == 0
        #endif
    }
}

// MARK: - Carbon Global Hotkey Controller (Lazy + Suspend + Rollback)

@MainActor
private final class GlobalHotkeyController {
    nonisolated private static let signature: OSType = 0x534B4C54 // 'SKLT'
    nonisolated private static let hotKeyIDValue: UInt32 = 1

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var handlerInstalled = false
    private(set) var activeBinding: HotkeyBinding?
    var onTrigger: (() -> Void)?

    init() {}

    private func ensureHandlerInstalled() -> Bool {
        if handlerInstalled { return true }
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userInfo -> OSStatus in
                guard let event, let userInfo else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr,
                      hotKeyID.signature == GlobalHotkeyController.signature,
                      hotKeyID.id == GlobalHotkeyController.hotKeyIDValue else {
                    return OSStatus(eventNotHandledErr)
                }
                let controller = Unmanaged<GlobalHotkeyController>.fromOpaque(userInfo).takeUnretainedValue()
                DispatchQueue.main.async {
                    controller.onTrigger?()
                }
                return noErr
            },
            1,
            &eventSpec,
            selfPtr,
            &eventHandlerRef
        )
        if status == noErr {
            handlerInstalled = true
            return true
        }
        return false
    }

    @discardableResult
    func register(_ binding: HotkeyBinding?) -> Bool {
        let previous = activeBinding
        unregister()
        guard let binding else { return true }
        guard ensureHandlerInstalled() else { return false }

        let hotKeyID = EventHotKeyID(signature: Self.signature, id: Self.hotKeyIDValue)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            binding.keyCode,
            binding.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            OptionBits(kEventHotKeyExclusive),
            &ref
        )
        if status == noErr, let ref {
            hotKeyRef = ref
            activeBinding = binding
            return true
        }
        // Roll back to previous binding on conflict
        if let previous {
            _ = registerWithoutRollback(previous)
        }
        return false
    }

    private func registerWithoutRollback(_ binding: HotkeyBinding) -> Bool {
        guard ensureHandlerInstalled() else { return false }
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: Self.hotKeyIDValue)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            binding.keyCode,
            binding.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            OptionBits(kEventHotKeyExclusive),
            &ref
        )
        if status == noErr, let ref {
            hotKeyRef = ref
            activeBinding = binding
            return true
        }
        return false
    }

    func suspend() {
        unregister()
    }

    func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        activeBinding = nil
    }

    deinit {
        MainActor.assumeIsolated {
            unregister()
            if let handler = eventHandlerRef { RemoveEventHandler(handler) }
        }
    }
}

// All reads and mutations of the lease run on the same queue, including exit.
final class SleepOverride: @unchecked Sendable {
    private let queue = DispatchQueue(label: "local.skylight.sleep")
    private var owned = false
    private let read: () -> Bool?
    private let write: (Bool) -> Bool

    private let disown: () -> Void
    private let alive: () -> Bool
    init(read: @escaping () -> Bool?, disown: @escaping () -> Void = {}, alive: @escaping () -> Bool = { true }, write: @escaping (Bool) -> Bool) {
        self.disown = disown
        self.alive = alive
        self.read = read
        self.write = write
    }

    private func change(_ enabled: Bool) -> Bool? {
        if !enabled && !owned { return read() }
        let before = read()
        if before == false && owned {
            // A previously owned setting was cleared externally.
            disown()
            owned = false
            return false
        }
        if enabled && before == nil { return nil }
        if before == enabled {
            if enabled && owned && !alive() {
                disown()
                owned = false
            }
            return before
        }
        guard write(enabled) else { return nil }
        owned = enabled
        let after = read()
        if enabled && after == false { disown(); owned = false }
        if enabled && after == nil {
            if write(false) && read() == false { owned = false }
            return nil
        }
        // A successful off relinquishes ownership. Another tool may immediately set it again.
        return after
    }

    func submit(_ enabled: Bool, ownership: @escaping @MainActor @Sendable (Bool) -> Void = { _ in }, completion: @escaping @MainActor @Sendable (Bool?) -> Void) {
        queue.async {
            let result = self.change(enabled)
            let owned = self.owned
            DispatchQueue.main.async { ownership(owned); completion(result) }
        }
    }

    func display(_ client: LidClient, completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        queue.async {
            let ok = self.owned && client.display()
            DispatchQueue.main.async { completion(ok) }
        }
    }

    func verify(_ completion: @escaping @MainActor @Sendable (Bool?) -> Void) {
        queue.async {
            guard self.owned else { return }
            var value = self.read()
            if value == true && !self.alive() { value = nil }
            if value == false { self.disown(); self.owned = false }
            DispatchQueue.main.async { [value] in completion(value) }
        }
    }

    func restore() -> Bool {
        queue.sync { !owned || change(false) == false }
    }
}

// MARK: - Main AwakeManager Engine

@MainActor
final class AwakeManager: ObservableObject {
    let diagnostics = SleepDiagnostics()
    let keyboard: KeyboardBacklight
    private var keyboardObserver: AnyCancellable?
    private var keyboardScreensAsleep = false
    private var keyboardExternalOnly = false
    private var screenObservers: [NSObjectProtocol] = []
    @Published var followKeyboardLight: Bool {
        didSet {
            defaults.set(followKeyboardLight, forKey: "awakeKeyboardFollowsPanel37")
            syncKeyboard()
        }
    }

    nonisolated static func muteKeyboard(enabled: Bool, active: Bool, screenAsleep: Bool,
                                         panelBlack: Bool, external: Bool, lidClosed: Bool = false) -> Bool {
        enabled && (external || (active && (screenAsleep || panelBlack || lidClosed)))
    }
    private func syncKeyboard() {
        guard monitoringStarted, !exiting else { return }
        keyboard.sync(dark: Self.muteKeyboard(enabled: followKeyboardLight, active: isActive,
            screenAsleep: keyboardScreensAsleep, panelBlack: displayDimmer.isBlack,
            external: keyboardExternalOnly, lidClosed: isLidClosed && closedLidEnabled && !stopOnClose))
    }
    private func observeKeyboard() {
        keyboard.sync(dark: false, retry: true)
        displayDimmer.onBlackChanged = { [weak self] _ in self?.syncKeyboard() }
        displayDimmer.onProblem = { [weak self] problem in
            guard let self else { return }
            self.panelProblem = problem
            if problem != nil && self.isIdleDimmed { self.isIdleDimmed = false }
        }
        keyboardObserver = external.$phase.map { $0 == .confirming || $0 == .active }
            .removeDuplicates().sink { [weak self] off in
                self?.keyboardExternalOnly = off
                self?.syncKeyboard()
            }
        let workspace = NSWorkspace.shared.notificationCenter
        for (event, asleep) in [(NSWorkspace.screensDidSleepNotification, true), (NSWorkspace.screensDidWakeNotification, false)] {
            screenObservers.append(workspace.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.keyboardScreensAsleep = asleep
                    self?.syncKeyboard()
                }
            })
        }
    }
    let external = ExternalDisplayController()
    private var externalChanges: AnyCancellable?
    private var missingChanges: AnyCancellable?
    var keepingAwake: Bool { isActive || external.keepOn }
    var currentDimPaused: Bool { external.phase.holdsPanel && editingBattery == battery }
    private var sleepRevision = 0 {
        didSet { diagnostics.revision += 1 }
    }
    var externalSleepWarning: Bool { systemSleepDisabled && !ownsSleepSetting }
    var idleLockActive: Bool { isActive && mode == .lock }
    var profileKeepsDisplayOn: Bool { isActive && keepScreenAwakeEnabled }
    var displayHeld: Bool { profileKeepsDisplayOn || external.keepOn || (shouldKeepDisplayUnlockedWhileClosed && isLidClosed) }
    @Published private(set) var countThroughVideo = false
    var offersVideoOverride: Bool {
        isActive && activeVideoPreference && (idleLockActive || (idleDimBuiltInEnabled && !displayHeld && !external.phase.holdsPanel))
    }
    func setCountThroughVideo(_ requested: Bool) {
        guard countThroughVideo != requested, !requested || offersVideoOverride else { return }
        countThroughVideo = requested
        playback = PlaybackIdle()
        sampleTask?.cancel()
        sampleTask = nil
    }
    var videoMayPauseLock: Bool { idleLockActive && protectVideo }
    var videoMayPauseDim: Bool {
        isActive && protectVideo && idleDimBuiltInEnabled && !displayHeld && !isLidClosed && !external.phase.holdsPanel
    }
    private var sleepWritePending = false
    private var restoredAt: TimeInterval?
    var externalWillYieldToLock: Bool { !isActive && mode == .lock }
    var profilePausesLock: Bool { isActive && mode == .unlocked }
    private var lastLeaseRead: TimeInterval = 0
    @Published private(set) var ownsSleepSetting = false {
        didSet {
            if oldValue != ownsSleepSetting && monitoringStarted {
                scheduleMonitor()
            }
        }
    }
    @Published private(set) var helperInstalled = false
    @Published private(set) var authorization = LidAuthorization.missing
    private var authorizationRevision = 0
    private var helperRefreshTask: Task<Void, Never>?
    private var hotkeyRecordingOwner: UUID?
    private var openViewCount = 0
    private func checkLease(_ uptime: Double) {
        guard ownsSleepSetting, uptime - lastLeaseRead >= 30 else { return }
        lastLeaseRead = uptime
        let revision = sleepRevision
        sleepOverride.verify { [weak self] value in
            guard let self, self.sleepRevision == revision, value != true else { return }
            if self.isActive { self.setActive(false) } else { self.clearClosedLidDisableSleep() }
            self.helperError = L10n.t("睡眠设置已改变或无法确认，已停止常醒。", "Sleep setting changed or unknown. Awake stopped.")
        }
    }
    private var exiting = false
    private let guardProcess = LidClient()
    private lazy var sleepOverride: SleepOverride = {
        SleepOverride(read: Self.sleepDisabled, disown: guardProcess.disown, alive: guardProcess.heartbeat, write: guardProcess.set)
    }()
    enum ToggleSource {
        case ui
        case notch
        case capsLock
        case hotkey
        case timer
    }

    nonisolated static func dimTarget(base: Float, target: Float, preview: Bool) -> Float {
        let start = min(1, max(0, base))
        let end = min(start, max(0, target))
        return preview ? start - (start - end) * 0.35 : end
    }

    nonisolated static func dimIdle(_ idle: Double, uptime: Double, restoredAt: Double?) -> Double {
        guard let restoredAt else { return idle }
        return min(idle, max(0, uptime - restoredAt))
    }

    nonisolated static func dimStage(idle: Double, timeout: Int) -> Int {
        let lead = min(5, max(1, timeout / 3))
        return idle >= Double(timeout) ? 2 : (idle >= Double(timeout - lead) ? 1 : 0)
    }

    @Published private(set) var stopOnClose = false
    private var lidPort: IONotificationPortRef?
    private var lidNotification: io_object_t = 0
    private var sleepObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var activationObserver: AnyCancellable?
    private var settingsObserver: AnyCancellable?
    func toggleLidTimer() {
        stopOnClose.toggle()
        syncKeyboard()
        guard isActive else {
            remainingSeconds = stopOnClose ? nil : configuredDurationSeconds
            return
        }
        if stopOnClose {
            stopCountdownTimer()
            remainingSeconds = nil
            didRequestDisplaySleepForClosedLid = false
            clearClosedLidDisableSleep()
            receiveLidSample(currentLid())
        } else {
            applyClosedLidPolicy()
            rescheduleTimer()
        }
        reconcileClosedDisplay()
        if monitoringStarted { scheduleMonitor() }
    }

    func selectTimer(_ preset: AwakeTimerPreset) {
        if stopOnClose && editingBattery == battery { toggleLidTimer() }
        editing.timerPreset = preset
    }

    func registerDashboardAppeared() {
        let isFirst = openViewCount == 0
        openViewCount += 1
        if isFirst {
            editingBattery = battery
        }
    }

    func registerDashboardDisappeared(owner: UUID) {
        openViewCount = max(0, openViewCount - 1)
        stopRecordingHotkey(owner: owner)
    }

    // Live runtime state
    @Published private(set) var isActive = false
    var helperAuthorized: Bool { authorization == .authorized }

    @Published private(set) var systemSleepDisabled = false
    @Published private(set) var helperBusy = false
    @Published var helperError = ""
    @Published private(set) var authorizationError = ""
    @Published var hotkeyError = ""
    @Published private(set) var accessibilityGranted = AXIsProcessTrusted()
    @Published private(set) var uppercaseTapActive = false
    @Published private(set) var isLidClosed = false {
        didSet { if oldValue != isLidClosed { syncKeyboard() } }
    }
    @Published private(set) var remainingSeconds: Int? = nil
    let hotspot = HotspotMonitor()
    @Published private(set) var isIdleDimmed = false
    @Published private(set) var panelProblem: BuiltInDisplayDimmer.Problem?
    @Published var isRecordingHotkey = false

    // Persisted user preferences
    @Published var timerPreset: AwakeTimerPreset {
        didSet {
            defaults.set(timerPreset.rawValue, forKey: Keys.timerPreset)
            if isActive {
                rescheduleTimer()
            } else {
                remainingSeconds = stopOnClose ? nil : configuredDurationSeconds
            }
        }
    }

    @Published var customMinutes: Int {
        didSet {
            let clamped = max(1, min(1440, customMinutes))
            if clamped != customMinutes {
                customMinutes = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.customMinutes)
            if timerPreset == .custom {
                if isActive {
                    rescheduleTimer()
                } else {
                    remainingSeconds = stopOnClose ? nil : clamped * 60
                }
            }
        }
    }

    @Published var closedLidEnabled: Bool {
        didSet {
            defaults.set(closedLidEnabled, forKey: Keys.closedLidEnabled)
            syncKeyboard()
            if isActive {
                applyClosedLidPolicy()
                if isLidClosed { reconcileClosedDisplay() }
                else { syncDisplayDimmingAndClosedLid() }
            }
        }
    }

    enum ScreenMode: String, Codable, CaseIterable {
        case system, lock, unlocked, bright
        var title: String {
            switch self {
            case .system: return L10n.t("系统默认", "System")
            case .lock: return L10n.t("锁屏", "Lock")
            case .unlocked: return L10n.t("不锁屏", "Unlocked")
            case .bright: return L10n.t("不熄屏不锁屏", "Keep On")
            }
        }
    }
    struct Profile: Codable {
        var timerPreset: AwakeTimerPreset
        var customMinutes: Int
        var closedLidEnabled: Bool
        var lockOnLidOpen: Bool
        var idleDimBuiltInEnabled: Bool
        var idleDimTargetBrightness: Double
        var idleDimDelayText: String
        var idleDimDelayUnit: AwakeIdleTimeUnit
        var keepHotspotEnabled: Bool
        var showMenuBarLED: Bool
        var shortcutMode: AwakeShortcutMode
        var preventUppercaseEnabled: Bool
        var preventCapsLockSyncOff: Bool
        var shortcutTriggerEnabled: Bool
        var mode: ScreenMode
        var lockText: String
        var lockUnit: AwakeIdleTimeUnit = .minutes
        // Missing on v3.2 profiles.
        var videoProtection: Bool? = true
        var protectVideo: Bool {
            get { videoProtection ?? true }
            set { videoProtection = newValue }
        }
        var hotkey: HotkeyBinding? = nil
        var delay: Int {
            min(86400, max(1, min(86400, Int(lockText) ?? 5)) * lockUnit.multiplier)
        }
    }
    @Published private var profiles: [Bool:Profile] = [:]
    @Published private(set) var battery = false
    @Published var editingBattery = false {
        didSet { if isRecordingHotkey { stopRecordingHotkey() } }
    }
    @Published private(set) var sleepMinutes: [Bool:Int] = [:]
    private var lastPowerRead = -10.0
    private var powerSource: CFRunLoopSource?
    private var powerObserver: AnyCancellable?
    private nonisolated static let powerChanged = Notification.Name("Skylight.powerSourceChanged")

    private func observePowerChanges() {
        guard let source = IOPSNotificationCreateRunLoopSource({ _ in
            NotificationCenter.default.post(name: AwakeManager.powerChanged, object: nil)
        }, nil)?.takeRetainedValue() else { return }
        powerObserver = NotificationCenter.default.publisher(for: Self.powerChanged)
            .sink { [weak self] _ in
                Task { @MainActor in self?.updatePower() }
            }
        powerSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }
    private var mode = ScreenMode.system
    private var lockSeconds = 300
    var editing: Profile {
        get { profiles[editingBattery]! }
        set { save(newValue, for: editingBattery) }
    }
    func setStatusVisible(_ visible: Bool) {
        guard var profile = profiles[battery] else { return }
        profile.showMenuBarLED = visible
        save(profile, for: battery)
    }
    private func save(_ profile: Profile, for source: Bool) {
        var profile = profile
        profile.idleDimDelayText = String(profile.idleDimDelayText.filter { $0.isASCII && $0.isNumber }.prefix(5))
        profile.lockText = String(profile.lockText.filter { $0.isASCII && $0.isNumber }.prefix(5))
        profiles[source] = profile
        defaults.set(try? JSONEncoder().encode(profile), forKey: source ? "battery32" : "mains32")
        if source == battery { applyProfile(profile) }
    }
    private func applyProfile(_ profile: Profile) {
        if activeVideoPreference != profile.protectVideo {
            setCountThroughVideo(false)
            activeVideoPreference = profile.protectVideo
            playback = PlaybackIdle()
            sampleTask?.cancel(); sampleTask = nil
        }
        let changed = mode != profile.mode
        if changed || (mode == .lock && lockSeconds != profile.delay) {
            lockCheck?.cancel()
            idleLock = IdleLock()
            lockUnconfirmed = false
        }
        if changed { setCountThroughVideo(false) }
        mode = profile.mode
        if isActive && (mode == .lock || mode == .bright) { external.setKeepOn(false) }
        lockSeconds = profile.delay
        if keepScreenAwakeEnabled != (mode == .bright) {
            keepScreenAwakeEnabled = mode == .bright
        } else if changed && isActive {
            if isLidClosed { reconcileClosedDisplay() }
            else { syncUserActivityTimer() }
        }
        if timerPreset != profile.timerPreset { timerPreset = profile.timerPreset }
        if customMinutes != profile.customMinutes { customMinutes = profile.customMinutes }
        if closedLidEnabled != profile.closedLidEnabled { closedLidEnabled = profile.closedLidEnabled }
        if lockOnLidOpen != profile.lockOnLidOpen { lockOnLidOpen = profile.lockOnLidOpen }
        if idleDimBuiltInEnabled != profile.idleDimBuiltInEnabled { idleDimBuiltInEnabled = profile.idleDimBuiltInEnabled }
        if idleDimTargetBrightness != profile.idleDimTargetBrightness { idleDimTargetBrightness = profile.idleDimTargetBrightness }
        if idleDimDelayText != profile.idleDimDelayText { idleDimDelayText = profile.idleDimDelayText }
        if idleDimDelayUnit != profile.idleDimDelayUnit { idleDimDelayUnit = profile.idleDimDelayUnit }
        if keepHotspotEnabled != profile.keepHotspotEnabled { keepHotspotEnabled = profile.keepHotspotEnabled }
        if showMenuBarLED != profile.showMenuBarLED { showMenuBarLED = profile.showMenuBarLED }
        let newKey = customHotkey != profile.hotkey
        if newKey {
            hotkeyController.unregister()
            customHotkey = profile.hotkey
        }
        if shortcutMode != profile.shortcutMode { shortcutMode = profile.shortcutMode }
        if preventUppercaseEnabled != profile.preventUppercaseEnabled { preventUppercaseEnabled = profile.preventUppercaseEnabled }
        if preventCapsLockSyncOff != profile.preventCapsLockSyncOff { preventCapsLockSyncOff = profile.preventCapsLockSyncOff }
        if shortcutTriggerEnabled != profile.shortcutTriggerEnabled { shortcutTriggerEnabled = profile.shortcutTriggerEnabled }
        else if newKey { syncShortcutActivation() }
        if countThroughVideo && !offersVideoOverride { setCountThroughVideo(false) }
        if monitoringStarted { scheduleMonitor(); prepareLockAlerts() }
    }
    private func updatePower() {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let source = IOPSGetProvidingPowerSourceType(snapshot)?.takeUnretainedValue() else { return }
        receivePower(source as String)
    }

    func receivePower(_ source: String) {
        guard !exiting else { return }
        let next: Bool
        switch source {
        case "Battery Power", "UPS Power": next = true
        case "AC Power": next = false
        default: return
        }
        guard next != battery, let profile = profiles[next] else { return }
        if isRecordingHotkey { stopRecordingHotkey() }
        setCountThroughVideo(false)
        battery = next
        // Only a real transition should interrupt editing the other profile.
        editingBattery = next
        applyProfile(profile)
        if isActive { rescheduleTimer() }
    }
    nonisolated static func displayTimes(_ output: String) -> [Bool:Int] {
        var result = [Bool:Int]()
        var source: Bool?
        for line in output.split(separator: "\n") {
            let parts = line.split(whereSeparator: { $0.isWhitespace })
            if line.hasSuffix(":") {
                source = line.contains("Battery Power") ? true : (line.contains("AC Power") ? false : nil)
            } else if let source, parts.first == "displaysleep", parts.count == 2,
                      let minutes = Int(parts[1]), minutes >= 0 { result[source] = minutes }
        }
        return result
    }
    func refreshDisplayTimes() async {
        sleepMinutes = await Task.detached(priority: .utility) {
            Self.displayTimes(AwakeCommandRunner.run("/usr/bin/pmset", ["-g","custom"], timeout: 3).stdout)
        }.value
    }

    struct PlaybackIdle {
        var lastVideo: TimeInterval?
        var watching = false
        var nextCheck: TimeInterval = 0
        static func isVideo(type: String, name: String, process: String, framework: String = "") -> Bool {
            guard ["PreventUserIdleDisplaySleep", "NoDisplaySleepAssertion"].contains(type) else { return false }
            let label = name.lowercased()
            let proc = process.lowercased()
            let fw = framework.lowercased()
            if label.contains("paused") || label.contains("inactive") { return false }
            if label.contains("audio") && !label.contains("video") && !label.contains("media") { return false }
            let excludedProcs: Set<String> = [
                "skylight", "caffeinate", "amphetamine", "keepingyouawake",
                "caffeine", "capsomnia", "powerd", "windowserver", "loginwindow"
            ]
            if excludedProcs.contains(proc) || label.contains("skylight awake") { return false }
            let videoHints = [
                "video", "movie", "media", "playback", "webkit", "htmlmediaelement",
                "wake lock", "fullscreen", "playing", "stream", "avplayer",
                "avfoundation", "presentation", "slideshow", "screen sharing"
            ]
            if videoHints.contains(where: label.contains) { return true }
            let videoFrameworks = [
                "com.apple.webcore", "com.apple.webkit", "com.apple.avfoundation",
                "com.apple.avkit", "com.apple.coremedia", "com.apple.mediatoolbox"
            ]
            if videoFrameworks.contains(where: fw.contains) { return true }
            let videoProcesses = [
                "safari", "com.apple.webkit.webcontent", "com.apple.webkit.gpu",
                "google chrome", "microsoft edge", "arc", "brave browser", "firefox", "opera", "vivaldi", "orion",
                "iina", "vlc", "mpv", "quicktime player", "tv", "infuse", "movist", "movist pro",
                "elmedia player", "potplayer", "bilibili", "tencentvideo", "iqiyi", "youku", "plex", "kodi",
                "zoom.us", "facetime", "microsoft teams", "feishu", "lark", "dingtalk"
            ]
            return videoProcesses.contains(where: { proc == $0 || proc.hasPrefix($0 + " ") })
        }
        static func playing() -> Bool {
            guard let rows = SleepRequest.readAssertions() else { return false }
            for (pid, entries) in rows where pid.int32Value != getpid() {
                for entry in entries {
                    guard (entry["AssertLevel"] as? NSNumber)?.intValue != 0,
                          let type = (entry["AssertType"] as? String) ?? (entry["AssertionTrueType"] as? String) else { continue }
                    if SleepRequest.isVideo(entry, type: type) { return true }
                }
            }
            return false
        }
        mutating func elapsed(raw: Double, now: Double, threshold: Double, force: Bool = false, query: () -> Bool) -> Double {
            if raw < 1 { lastVideo = nil; nextCheck = 0; watching = false }
            if raw >= min(5, max(1, threshold - 1)) && (force || now >= nextCheck || (lastVideo == nil && raw >= threshold && nextCheck > now + 1)) {
                let active = query()
                if active || watching { lastVideo = now }
                watching = active
                nextCheck = now + (raw >= threshold ? 1 : min(3, threshold - raw))
            }
            if watching { return 0 }
            return min(raw, lastVideo.map { max(0, now - $0) } ?? raw)
        }
    }
    private var activeVideoPreference = true
    private var protectVideo: Bool { activeVideoPreference && !countThroughVideo }
    private var playback = PlaybackIdle()
    private var lockCheck: Task<Void, Never>?
    private var sampleTask: Task<Void, Never>?
    private func effectiveIdle() -> Double {
        let raw = Self.readUserIdleSeconds()
        guard protectVideo else { return raw }
        let now = ProcessInfo.processInfo.systemUptime
        let threshold = Double(min(mode == .lock ? lockSeconds : 86400,
                                   idleDimBuiltInEnabled && !external.phase.holdsPanel ? idleDimTimeoutSeconds : 86400))
        if raw < 1 { playback = PlaybackIdle() }
        if raw >= min(5, max(1, threshold - 1)), now >= playback.nextCheck, sampleTask == nil {
            sampleTask = Task { [weak self] in
                let playing = await Task.detached(priority: .utility) { PlaybackIdle.playing() }.value
                guard !Task.isCancelled, let self else { return }
                self.sampleTask = nil
                _ = self.playback.elapsed(raw: Self.readUserIdleSeconds(),
                    now: ProcessInfo.processInfo.systemUptime, threshold: threshold, force: true) { playing }
            }
        }
        if playback.watching { return 0 }
        return min(raw, playback.lastVideo.map { max(0, now - $0) } ?? raw)
    }

    private var requestedLockAlerts = false
    @Published private(set) var lockAlertsUnavailable = false
    private func prepareLockAlerts() {
        guard isActive, mode == .lock || lockOnLidOpen else { return }
        if !requestedLockAlerts {
            requestedLockAlerts = true
            Task { [weak self] in
                let granted = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                self?.lockAlertsUnavailable = granted != true
            }
        } else if lockAlertsUnavailable {
            refreshLockAlertStatus()
        }
    }

    func refreshLockAlertStatus() {
        guard requestedLockAlerts || lockAlertsUnavailable else { return }
        Task { [weak self] in
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            let available = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
            self?.lockAlertsUnavailable = !available
        }
    }

    struct IdleLock {
        var sent = false
        mutating func due(idle: Double, seconds: Int) -> Bool {
            guard idle.isFinite, idle >= Double(min(86400, max(1, seconds))) else {
                sent = false
                return false
            }
            guard !sent else { return false }
            sent = true
            return true
        }
    }
    private var idleLock = IdleLock()
    @Published private(set) var lockUnconfirmed = false
    @Published var keepScreenAwakeEnabled: Bool {
        didSet {
            defaults.set(keepScreenAwakeEnabled, forKey: Keys.keepScreenAwakeEnabled)
            idleLock = IdleLock()
            if keepScreenAwakeEnabled {
                didRequestDisplaySleepForClosedLid = false
            }
            if isActive {
                if keepScreenAwakeEnabled && displayDimmer.isDimmed && !isLidClosed {
                    displayDimmer.restore(animated: true)
                    isIdleDimmed = false
                }
                syncIOPMAssertions()
                syncUserActivityTimer()
                syncDisplayDimmingAndClosedLid()
            }
        }
    }

    @Published var idleDimBuiltInEnabled: Bool {
        didSet {
            defaults.set(idleDimBuiltInEnabled, forKey: Keys.idleDimBuiltInEnabled)
            // A pending fade has a saved level before the first frame arrives.
            // Cancel it even when the status badge has not appeared yet.
            if !idleDimBuiltInEnabled && !isLidClosed {
                if displayDimmer.isDimmed || displayDimmer.problem != nil {
                    displayDimmer.restore(animated: true)
                }
                if isIdleDimmed { isIdleDimmed = false }
            }
        }
    }

    @Published var idleDimTargetBrightness: Double {
        didSet {
            let clamped = min(max(idleDimTargetBrightness, 0), 1)
            if clamped != idleDimTargetBrightness {
                idleDimTargetBrightness = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.idleDimTargetBrightness)
            if displayDimmer.isDimmed && !isLidClosed {
                syncDisplayDimmingAndClosedLid()
            }
        }
    }

    @Published var idleDimDelayText: String {
        didSet {
            let filtered = idleDimDelayText.filter { $0.isASCII && $0.isNumber }
            if filtered != idleDimDelayText {
                idleDimDelayText = filtered
                return
            }
            defaults.set(filtered, forKey: Keys.idleDimDelayText)
        }
    }

    @Published var idleDimDelayUnit: AwakeIdleTimeUnit {
        didSet {
            defaults.set(idleDimDelayUnit.rawValue, forKey: Keys.idleDimDelayUnit)
        }
    }

    @Published var lockOnLidOpen: Bool {
        didSet {
            defaults.set(lockOnLidOpen, forKey: Keys.lockOnLidOpen)
            if isActive {
                syncIOPMAssertions()
                syncUserActivityTimer()
                syncDisplayDimmingAndClosedLid()
            }
        }
    }

    @Published var shortcutTriggerEnabled: Bool {
        didSet {
            defaults.set(shortcutTriggerEnabled, forKey: Keys.shortcutTriggerEnabled)
            if !shortcutTriggerEnabled {
                stopRecordingHotkey(resumeExisting: false)
                hotkeyError = ""
            }
            syncShortcutActivation()
        }
    }

    @Published var shortcutMode: AwakeShortcutMode {
        didSet {
            defaults.set(shortcutMode.rawValue, forKey: Keys.shortcutMode)
            if shortcutMode != .custom {
                stopRecordingHotkey(resumeExisting: false)
                hotkeyError = ""
            }
            syncShortcutActivation()
        }
    }

    @Published var preventUppercaseEnabled: Bool {
        didSet {
            defaults.set(preventUppercaseEnabled, forKey: Keys.preventUppercaseEnabled)
            accessibilityGranted = AXIsProcessTrusted()
            if !preventUppercaseEnabled {
                restoreSecureInputOverrideIfNeeded(restoreHardwareOn: false)
            }
            updateUppercaseTap()
        }
    }

    @Published var showMenuBarLED: Bool {
        didSet {
            defaults.set(showMenuBarLED, forKey: Keys.showMenuBarLED)
        }
    }

    @Published var keepHotspotEnabled: Bool {
        didSet {
            defaults.set(keepHotspotEnabled, forKey: Keys.keepHotspotEnabled)
            syncHotspotTimer()
        }
    }

    @Published var preventCapsLockSyncOff: Bool {
        didSet {
            defaults.set(preventCapsLockSyncOff, forKey: Keys.preventCapsLockSyncOff)
        }
    }

    @Published var customHotkey: HotkeyBinding? {
        didSet {
            if let binding = customHotkey, let data = try? JSONEncoder().encode(binding) {
                defaults.set(data, forKey: Keys.customHotkey)
            } else {
                defaults.removeObject(forKey: Keys.customHotkey)
            }
        }
    }

    private enum Keys {
        static let timerPreset = "skylightAwakeTimerPreset"
        static let customMinutes = "skylightAwakeCustomMinutes"
        static let closedLidEnabled = "skylightAwakeClosedLidEnabled"
        static let keepScreenAwakeEnabled = "skylightAwakeKeepScreenAwakeEnabled"
        static let legacyKeepDisplayAwake = "skylightAwakeKeepDisplayAwakeEnabled"
        static let legacyPreventScreenLock = "skylightAwakePreventScreenLockEnabled"
        static let legacyComputerUseEnabled = "skylightAwakeComputerUseEnabled"
        static let idleDimBuiltInEnabled = "skylightAwakeIdleDimBuiltInEnabled"
        static let idleDimTargetBrightness = "skylightAwakeIdleDimTargetBrightness"
        static let idleDimDelayText = "skylightAwakeIdleDimDelayText"
        static let idleDimDelayUnit = "skylightAwakeIdleDimDelayUnit"
        static let lockOnLidOpen = "skylightAwakeLockOnLidOpen"
        static let shortcutTriggerEnabled = "skylightAwakeShortcutTriggerEnabled"
        static let shortcutMode = "skylightAwakeShortcutMode"
        static let preventUppercaseEnabled = "skylightAwakePreventUppercaseEnabled"
        static let showMenuBarLED = "skylightAwakeShowMenuBarLED"
        static let keepHotspotEnabled = "skylightAwakeKeepHotspotEnabled"
        static let preventCapsLockSyncOff = "skylightAwakePreventCapsLockSyncOff"
        static let customHotkey = "skylightAwakeCustomHotkey"
        static let secureInputOverrideActive = "skylightAwakeSecureInputOverrideActive"
    }

    var isCapsLockTriggerActive: Bool {
        shortcutTriggerEnabled && shortcutMode == .capsLock
    }

    var isCustomHotkeyTriggerActive: Bool {
        shortcutTriggerEnabled && shortcutMode == .custom
    }

    var idleDimTimeoutSeconds: Int {
        let raw = Int(idleDimDelayText) ?? 3
        let clampedVal = max(1, min(3600, raw))
        return max(3, min(86_400, clampedVal * idleDimDelayUnit.multiplier))
    }

    private let defaults: UserDefaults
    private var systemAssertionID: IOPMAssertionID = 0
    private var displayAssertionID: IOPMAssertionID = 0
    private var hasSystemAssertion = false
    private var hasDisplayAssertion = false

    private let capsLockReader = SystemCapsLockReader()
    private let capsLockWriter = CapsLockWriteCoordinator()
    private let dedicatedTap = DedicatedCapsLockTap()
    private let hotkeyController = GlobalHotkeyController()
    private let displayDimmer: BuiltInDisplayDimmer
    #if SKYLIGHT_TEST
    var testDimmer: BuiltInDisplayDimmer { displayDimmer }
    #endif
    private lazy var secureFocusWatcher = SecureInputFocusWatcher { [weak self] in
        self?.syncSecureInputCapsLockOverride()
    }

    private var globalFlagsMonitor: Any?
    private var localFlagsMonitor: Any?
    private var hotkeyRecorderMonitor: Any?
    private var inputSourceObserver: NSObjectProtocol?
    private var lifecycleObservers: [NSObjectProtocol] = []
    private var signalSources: [DispatchSourceSignal] = []

    private var countdownTimer: Timer?
    @Published private(set) var deadline: Date?
    private var monitorTimer: Timer?
    private var userActivityTimer: Timer?
    private var userActivityAssertionID: IOPMAssertionID = 0

    private var lastCapsLockState = false
    private var suppressCapsLockEventsUntil: TimeInterval = 0
    private var recentExplicitUserActionUntil: TimeInterval = 0
    private var suppressInputSourceRecoveryUntil: TimeInterval = 0
    private var pendingCapsLockOffWorkItem: DispatchWorkItem?
    private var pendingInputSourceRecoveryWorkItem: DispatchWorkItem?
    private var secureInputOverrideActive = false
    private var secureInputWriteInFlight = false

    struct LidTracker {
        var closed: Bool?
        mutating func opened(on sample: Bool?) -> Bool {
            guard let sample else { return false }
            defer { closed = sample }
            return closed == true && !sample
        }
    }
    private var lidTracker = LidTracker()
    private var didRequestDisplaySleepForClosedLid = false
    private var monitoringStarted = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.keyboard = KeyboardBacklight(defaults: defaults)
        self.displayDimmer = BuiltInDisplayDimmer(defaults: defaults)
        self.followKeyboardLight = defaults.object(forKey: "awakeKeyboardFollowsPanel37") as? Bool ?? true
        let savedPreset = AwakeTimerPreset(rawValue: defaults.string(forKey: Keys.timerPreset) ?? "") ?? .off
        self.timerPreset = savedPreset
        let savedCustomMin = defaults.object(forKey: Keys.customMinutes) as? Int ?? 45
        self.customMinutes = max(1, min(1440, savedCustomMin))
        self.closedLidEnabled = defaults.object(forKey: Keys.closedLidEnabled) as? Bool ?? true
        let legacyScreenOn = (defaults.object(forKey: Keys.legacyKeepDisplayAwake) as? Bool ?? false)
            || (defaults.object(forKey: Keys.legacyPreventScreenLock) as? Bool ?? false)
            || (defaults.object(forKey: Keys.legacyComputerUseEnabled) as? Bool ?? false)
        self.keepScreenAwakeEnabled = defaults.object(forKey: Keys.keepScreenAwakeEnabled) as? Bool ?? legacyScreenOn
        self.idleDimBuiltInEnabled = defaults.object(forKey: Keys.idleDimBuiltInEnabled) as? Bool ?? false
        let savedDimBrightness = defaults.object(forKey: Keys.idleDimTargetBrightness) as? Double ?? 0.0
        self.idleDimTargetBrightness = (min(max(savedDimBrightness, 0), 1) * 10).rounded() / 10
        self.idleDimDelayText = defaults.string(forKey: Keys.idleDimDelayText) ?? "3"
        self.idleDimDelayUnit = AwakeIdleTimeUnit(rawValue: defaults.string(forKey: Keys.idleDimDelayUnit) ?? "") ?? .minutes
        self.lockOnLidOpen = defaults.object(forKey: Keys.lockOnLidOpen) as? Bool ?? false
        self.shortcutTriggerEnabled = defaults.object(forKey: Keys.shortcutTriggerEnabled) as? Bool ?? false
        self.shortcutMode = AwakeShortcutMode(rawValue: defaults.string(forKey: Keys.shortcutMode) ?? "") ?? .capsLock
        self.preventUppercaseEnabled = defaults.object(forKey: Keys.preventUppercaseEnabled) as? Bool ?? true
        self.showMenuBarLED = defaults.object(forKey: Keys.showMenuBarLED) as? Bool ?? true
        self.keepHotspotEnabled = defaults.object(forKey: Keys.keepHotspotEnabled) as? Bool ?? false
        self.preventCapsLockSyncOff = defaults.object(forKey: Keys.preventCapsLockSyncOff) as? Bool ?? false

        if let data = defaults.data(forKey: Keys.customHotkey),
           let decoded = try? JSONDecoder().decode(HotkeyBinding.self, from: data) {
            self.customHotkey = decoded
        } else {
            self.customHotkey = nil
        }

        self.remainingSeconds = configuredDurationSeconds
        let initialLid = currentLid()
        self.isLidClosed = initialLid ?? false
        self.lidTracker.closed = initialLid
        var legacy = Profile(timerPreset: timerPreset, customMinutes: customMinutes, closedLidEnabled: closedLidEnabled, lockOnLidOpen: lockOnLidOpen, idleDimBuiltInEnabled: idleDimBuiltInEnabled, idleDimTargetBrightness: idleDimTargetBrightness, idleDimDelayText: idleDimDelayText, idleDimDelayUnit: idleDimDelayUnit, keepHotspotEnabled: keepHotspotEnabled, showMenuBarLED: showMenuBarLED, shortcutMode: shortcutMode, preventUppercaseEnabled: preventUppercaseEnabled, preventCapsLockSyncOff: preventCapsLockSyncOff, shortcutTriggerEnabled: shortcutTriggerEnabled,
            mode: keepScreenAwakeEnabled ? .bright : (defaults.bool(forKey: "awakeIdleLock") ? .lock : .system),
            lockText: String(min(1440, max(1, defaults.object(forKey: "awakeLockMinutes") as? Int ?? 5))))
        legacy.hotkey = customHotkey
        for source in [false,true] {
            let key = source ? "battery32" : "mains32"
            profiles[source] = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Profile.self, from: $0) } ?? legacy
            if defaults.data(forKey: key) == nil { defaults.set(try? JSONEncoder().encode(legacy), forKey: key) }
        }
        // Only changes affecting shared controls propagate to the menu bar and dashboard.
        missingChanges = diagnostics.$missing.dropFirst().sink { [weak self] _ in self?.objectWillChange.send() }
        externalChanges = external.$keepOn.combineLatest(external.$phase.map(\.holdsPanel).removeDuplicates())
            .dropFirst().sink { [weak self] _, _ in self?.objectWillChange.send() }
    }

    func receiveSleepSample(_ disabled: Bool) {
        guard !exiting, !sleepWritePending, !helperBusy, systemSleepDisabled != disabled else { return }
        systemSleepDisabled = disabled
    }

    /// Must be called after NSApplication has started (never synchronously inside App.init).
    func startMonitoring() {
        guard !monitoringStarted else { return }
        monitoringStarted = true
        observeKeyboard()
        diagnostics.onRepair = { [weak self] missing in self?.repairRequests(missing) ?? false }
        diagnostics.onGlobalState = { [weak self] in self?.receiveSleepSample($0) }
        external.canSwitch = { [weak self] in
            guard let self, !self.exiting, self.currentLid() == false,
                  ProcessInfo.processInfo.thermalState != .critical else { return false }
            return Self.isScreenLocked() == false
        }
        external.mustRestore = { [weak self] in
            self?.currentLid() == true || ProcessInfo.processInfo.thermalState == .critical
        }
        external.onRestore = { [weak self] in
            // Give the user a chance to see the panel again even after a long idle period.
            self?.restoredAt = ProcessInfo.processInfo.systemUptime
        }
        external.prepare = { [weak self] in
            guard let self, self.displayDimmer.restore() else { return false }
            self.isIdleDimmed = false
            return true
        }
        external.onKeepChange = { [weak self] value in
            guard let self, !self.exiting else { return false }
            if value && (self.idleLockActive || self.profileKeepsDisplayOn || self.lockUnconfirmed) { return false }
            self.syncIOPMAssertions()
            self.syncUserActivityTimer()
            return !value || (self.hasSystemAssertion && self.hasDisplayAssertion && self.activityAccepted == true && self.userActivityAssertionID != 0)
        }
        external.start()
        lastCapsLockState = readCurrentHardwareCapsLock()
        observePowerChanges()
        updatePower()
        editingBattery = battery
        applyProfile(editing)

        // Crash recovery: restore brightness if a previous run died while dimmed.
        if displayDimmer.isDimmed {
            displayDimmer.restore()
        }
        // Crash recovery: clear stale secure-input override flag.
        if defaults.bool(forKey: Keys.secureInputOverrideActive) {
            defaults.set(false, forKey: Keys.secureInputOverrideActive)
        }

        dedicatedTap.onCapsLockFlagsEvent = { [weak self] in
            self?.handleCapsLockObservedChange()
        }

        hotkeyController.onTrigger = { [weak self] in
            self?.toggle(source: .hotkey)
        }
        syncShortcutActivation()

        setupMonitors()
        setupLifecycleAndSignalCleanup()

        Task { [weak self] in
            await self?.refreshHelperStatus()
            await self?.syncInitialCapsLockIfNeeded()
        }
    }

    var configuredDurationSeconds: Int? {
        switch timerPreset {
        case .off: return nil
        case .custom: return max(1, customMinutes) * 60
        default: return timerPreset.durationSeconds
        }
    }

    var ledState: AwakeLEDState {
        if !helperError.isEmpty || externalSleepWarning || !diagnostics.missing.isEmpty || lockUnconfirmed {
            return .error
        }
        return keepingAwake ? .active : .off
    }

    var statusBadgeTitle: String {
        if keepingAwake && !diagnostics.missing.isEmpty { return L10n.t("常醒请求缺失", "Request missing") }
        if !isActive {
            return external.keepOn ? L10n.t("仅外屏常亮", "External only") : L10n.t("已关闭", "Off")
        }
        var parts: [String] = []
        if stopOnClose { return L10n.t("合盖即关", "Off on Close") }
        if closedLidEnabled && helperAuthorized && ownsSleepSetting && systemSleepDisabled {
            parts.append(L10n.t("合盖不休眠", "Closed-Lid"))
        } else {
            parts.append(L10n.t("防空闲休眠", "Idle Awake"))
        }
        if external.keepOn { parts.append(L10n.t("外屏常亮", "External on")) }
        else if mode == .lock { parts.append(L10n.t("空闲锁屏", "Idle Lock")) }
        else if mode == .unlocked { parts.append(L10n.t("不锁屏", "Unlocked")) }
        if keepScreenAwakeEnabled {
            parts.append(L10n.t("不熄屏·不锁屏", "No Dim / Lock"))
        }
        return parts.joined(separator: " · ")
    }

    var formattedCountdown: String {
        if stopOnClose { return L10n.t("合盖", "Lid") }
        guard let secs = remainingSeconds else { return "∞" }
        let clamped = max(0, secs)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let seconds = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    var compactCountdownLabel: String? {
        guard isActive, let secs = remainingSeconds else { return nil }
        let clamped = max(0, secs)
        if clamped >= 3600 {
            let h = clamped / 3600
            let m = (clamped % 3600) / 60
            return m > 0 ? "\(h)h\(m)m" : "\(h)h"
        } else if clamped >= 60 {
            let m = (clamped + 59) / 60
            return "\(m)m"
        } else {
            return "\(clamped)s"
        }
    }

    func toggle(source: ToggleSource = .ui) {
        setActive(!isActive, source: source)
    }

    private func currentLid() -> Bool? {
        #if SKYLIGHT_TEST
        return false
        #else
        return Self.readClamshellClosed()
        #endif
    }

    func setActive(_ active: Bool, source: ToggleSource = .ui) {
        guard active != isActive else { return }
        if active && ProcessInfo.processInfo.thermalState == .critical {
            helperError = L10n.t("系统温度过高，请降温后再开启。", "System is too hot. Allow it to cool first.")
            return
        }
        if !active || mode == .lock || mode == .bright { external.setKeepOn(false) }
        if !active { stopOnClose = false }
        helperError = ""
        cancelPendingCapsLockOff()
        cancelPendingInputSourceRecovery()

        let nowUptime = ProcessInfo.processInfo.systemUptime
        if source != .capsLock {
            recentExplicitUserActionUntil = nowUptime + 3.0
            suppressInputSourceRecoveryUntil = nowUptime + 0.8
        }

        if !active {
            // Restore dimmed display brightness BEFORE reenabling system sleep.
            if displayDimmer.isDimmed {
                displayDimmer.restore(animated: source != .timer && !isLidClosed)
            }
            isIdleDimmed = false
            didRequestDisplaySleepForClosedLid = false
            restoreSecureInputOverrideIfNeeded(restoreHardwareOn: false)
        }

        idleLock = IdleLock()
        lockUnconfirmed = false
        lockCheck?.cancel()
        sampleTask?.cancel(); sampleTask = nil
        playback = PlaybackIdle()
        if active {
            let lid = currentLid()
            lidTracker.closed = lid
            if let lid { isLidClosed = lid }
        }
        isActive = active
        if !active { setCountThroughVideo(false) }
        diagnostics.expect(requestedAssertions)
        syncKeyboard()
        if active && stopOnClose && lidTracker.closed == true { setActive(false); return }
        if monitoringStarted { scheduleMonitor() }

        #if SKYLIGHT_TEST
        if !monitoringStarted {
            if active { rescheduleTimer() }
            else { stopCountdownTimer(); remainingSeconds = configuredDurationSeconds }
            return
        }
        #endif
        // Sync physical Caps Lock LED via confirmed background writer when triggered externally,
        // while never trapping the user in ALL CAPS if Prevent All-Caps lacks Accessibility access.
        if isCapsLockTriggerActive && source != .capsLock {
            let safeToTurnOnHardwareLED = !preventUppercaseEnabled || AXIsProcessTrusted()
            if !active || safeToTurnOnHardwareLED {
                suppressCapsLockEventsUntil = nowUptime + 0.9
                lastCapsLockState = active
                capsLockWriter.requestSet(active) { [weak self] _ in
                    guard let self else { return }
                    self.suppressCapsLockEventsUntil = ProcessInfo.processInfo.systemUptime + 0.25
                    self.lastCapsLockState = self.readCurrentHardwareCapsLock()
                }
            }
        }

        if active {
            prepareLockAlerts()
            syncIOPMAssertions()
            syncUserActivityTimer()
            applyClosedLidPolicy()
            rescheduleTimer()
            accessibilityGranted = AXIsProcessTrusted()
            updateUppercaseTap()
            syncHotspotTimer()
            syncDisplayDimmingAndClosedLid()
            syncSecureInputCapsLockOverride()
        } else {
            releaseIOPMAssertions()
            syncUserActivityTimer()
            clearClosedLidDisableSleep()
            stopCountdownTimer()
            remainingSeconds = configuredDurationSeconds
            dedicatedTap.stop()
            secureFocusWatcher.stop()
            uppercaseTapActive = false
            syncHotspotTimer()
        }
    }

    private func syncShortcutActivation() {
        if monitoringStarted { scheduleMonitor() }
        if isCustomHotkeyTriggerActive, let binding = customHotkey {
            if !hotkeyController.register(binding) {
                hotkeyError = L10n.t("该配置的快捷键已被占用。", "Shortcut unavailable for this profile.")
            } else { hotkeyError = "" }
        } else {
            hotkeyController.unregister()
        }
        if !isCapsLockTriggerActive {
            cancelPendingCapsLockOff()
            cancelPendingInputSourceRecovery()
            restoreSecureInputOverrideIfNeeded(restoreHardwareOn: false)
        } else {
            lastCapsLockState = readCurrentHardwareCapsLock()
        }
        updateUppercaseTap()
    }

    // MARK: - Hotkey Recorder

    func startRecordingHotkey(owner: UUID? = nil) {
        stopRecordingHotkey()
        hotkeyError = ""
        hotkeyRecordingOwner = owner
        isRecordingHotkey = true
        hotkeyController.suspend()
        NSApp.activate(ignoringOtherApps: true)
        hotkeyRecorderMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, self.isRecordingHotkey else { return event }
            if event.keyCode == 53 { // Escape cancels
                self.stopRecordingHotkey(resumeExisting: true)
                return nil
            }
            if let binding = HotkeyBinding.from(event: event) {
                self.stopRecordingHotkey(resumeExisting: false)
                if self.editingBattery != self.battery {
                    self.editing.hotkey = binding
                    self.syncShortcutActivation()
                } else if self.hotkeyController.register(binding) {
                    self.editing.hotkey = binding
                    self.hotkeyError = ""
                } else {
                    self.hotkeyError = L10n.t("该快捷键已被系统或其他应用占用，请换一个组合。", "Shortcut is already in use by another app.")
                }
                return nil
            }
            return nil
        }
    }

    func stopRecordingHotkey(resumeExisting: Bool = true, owner: UUID? = nil) {
        if let owner, let activeOwner = hotkeyRecordingOwner, activeOwner != owner {
            return
        }
        let wasRecording = isRecordingHotkey
        isRecordingHotkey = false
        hotkeyRecordingOwner = nil
        if let monitor = hotkeyRecorderMonitor {
            NSEvent.removeMonitor(monitor)
            hotkeyRecorderMonitor = nil
        }
        if wasRecording && resumeExisting && isCustomHotkeyTriggerActive, let existing = customHotkey {
            _ = hotkeyController.register(existing)
        }
    }

    func clearCustomHotkey() {
        stopRecordingHotkey(resumeExisting: false)
        hotkeyError = ""
        editing.hotkey = nil
        syncShortcutActivation()
    }

    // MARK: - Accessibility Permission & Uppercase Tap

    func requestAccessibilityPermission() {
        let key = "AXTrustedCheckOptionPrompt"
        let options = [key: true] as CFDictionary
        accessibilityGranted = AXIsProcessTrustedWithOptions(options)
        if !accessibilityGranted,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        updateUppercaseTap()
    }

    func refreshAccessibilityStatus() {
        let trusted = AXIsProcessTrusted()
        if trusted != accessibilityGranted {
            accessibilityGranted = trusted
        }
        updateUppercaseTap()
    }

    private func updateUppercaseTap() {
        if isActive && preventUppercaseEnabled && isCapsLockTriggerActive {
            accessibilityGranted = AXIsProcessTrusted()
            if accessibilityGranted {
                uppercaseTapActive = dedicatedTap.start()
                if uppercaseTapActive {
                    secureFocusWatcher.start()
                }
            } else {
                dedicatedTap.stop()
                secureFocusWatcher.stop()
                uppercaseTapActive = false
            }
        } else {
            dedicatedTap.stop()
            secureFocusWatcher.stop()
            uppercaseTapActive = false
        }
    }

    // MARK: - Secure Input (Password Field) Temporary Hardware Caps Lock Release

    private func syncSecureInputCapsLockOverride() {
        guard !secureInputWriteInFlight else { return }
        let shouldOverride = isActive
            && preventUppercaseEnabled
            && isCapsLockTriggerActive
            && accessibilityGranted
            && SecureInputDetector.isFocusedInSecureTextField()

        if shouldOverride {
            guard !secureInputOverrideActive else { return }
            let physicalOn = readCurrentHardwareCapsLock()
            guard physicalOn else {
                secureInputOverrideActive = true
                defaults.set(true, forKey: Keys.secureInputOverrideActive)
                return
            }
            secureInputWriteInFlight = true
            suppressCapsLockEventsUntil = ProcessInfo.processInfo.systemUptime + 1.0
            capsLockWriter.requestSet(false) { [weak self] ok in
                guard let self else { return }
                self.secureInputWriteInFlight = false
                if ok {
                    self.secureInputOverrideActive = true
                    self.defaults.set(true, forKey: Keys.secureInputOverrideActive)
                    self.lastCapsLockState = false
                }
                self.suppressCapsLockEventsUntil = ProcessInfo.processInfo.systemUptime + 0.25
            }
        } else if secureInputOverrideActive {
            restoreSecureInputOverrideIfNeeded(restoreHardwareOn: isActive && isCapsLockTriggerActive)
        }
    }

    private func restoreSecureInputOverrideIfNeeded(restoreHardwareOn: Bool) {
        guard secureInputOverrideActive else { return }
        secureInputOverrideActive = false
        defaults.set(false, forKey: Keys.secureInputOverrideActive)
        guard restoreHardwareOn else { return }

        secureInputWriteInFlight = true
        suppressCapsLockEventsUntil = ProcessInfo.processInfo.systemUptime + 1.0
        capsLockWriter.requestSet(true) { [weak self] _ in
            guard let self else { return }
            self.secureInputWriteInFlight = false
            self.lastCapsLockState = self.readCurrentHardwareCapsLock()
            self.suppressCapsLockEventsUntil = ProcessInfo.processInfo.systemUptime + 0.25
        }
    }

    // MARK: - IOKit Sleep Assertions

    private var shouldKeepDisplayUnlockedWhileClosed: Bool {
        isActive && closedLidEnabled && helperAuthorized && !stopOnClose && !lockOnLidOpen && mode != .lock
    }

    private func reconcileClosedDisplay() {
        guard monitoringStarted, isActive, isLidClosed, !systemSleeping, !exiting else { return }
        syncIOPMAssertions()
        syncUserActivityTimer()
        syncDisplayDimmingAndClosedLid()
    }

    var requestedAssertions: AwakeRequests {
        guard keepingAwake else { return [] }
        return displayHeld ? [.system, .display] : [.system]
    }

    nonisolated static func mayRepair(awake: Bool, lidOpen: Bool, unlocked: Bool,
                                      cool: Bool, powerOK: Bool, stopping: Bool) -> Bool {
        awake && lidOpen && unlocked && cool && powerOK && !stopping
    }

    // Deliberately independent from the privileged lid helper, global pmset
    // settings and user activity pulses. Never release another app's request.
    private func repairRequests(_ missing: AwakeRequests) -> Bool {
        #if SKYLIGHT_TEST
        return false
        #else
        let heat = ProcessInfo.processInfo.thermalState
        guard monitoringStarted, diagnostics.guarding, !missing.isEmpty,
              requestedAssertions.isSuperset(of: missing),
              Self.mayRepair(awake: keepingAwake, lidOpen: currentLid() == false,
                             unlocked: Self.isScreenLocked() == false && !lockUnconfirmed,
                             cool: heat == .nominal || heat == .fair,
                             powerOK: IOPSGetBatteryWarningLevel() == kIOPSLowBatteryWarningNone,
                             stopping: exiting || systemSleeping || (idleLockActive && idleLock.sent)) else { return false }
        func expired(_ id: IOPMAssertionID, name: String) -> Bool {
            let properties = id == 0 ? nil : IOPMAssertionCopyProperties(id)?.takeRetainedValue()
            let entry = properties as? [String:Any]
            guard properties == nil || entry != nil else { return false }
            switch AwakeRequests.recovery(id: id, name: name, owner: getpid(), properties: entry) {
            case .acquire: return true
            case .replaceInactive: return IOPMAssertionRelease(id) == kIOReturnSuccess
            case .skip: return false
            }
        }
        var replace = AwakeRequests()
        if missing.contains(.system), expired(systemAssertionID, name: AwakeRequests.systemName) {
            hasSystemAssertion = false
            systemAssertionID = 0
            replace.insert(.system)
        }
        if missing.contains(.display), expired(displayAssertionID, name: AwakeRequests.displayName) {
            hasDisplayAssertion = false
            displayAssertionID = 0
            replace.insert(.display)
        }
        guard !replace.isEmpty else { return false }
        syncIOPMAssertions(only: replace)
        return true
        #endif
    }

    private func syncIOPMAssertions(only: AwakeRequests = [.system, .display]) {
        guard monitoringStarted else { return }
        diagnostics.expect(requestedAssertions)
        guard isActive || external.keepOn else {
            releaseIOPMAssertions()
            return
        }
        if only.contains(.system) && !hasSystemAssertion {
            var id: IOPMAssertionID = 0
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                AwakeRequests.systemName as CFString,
                &id
            )
            if result == kIOReturnSuccess && id != 0 {
                systemAssertionID = id
                hasSystemAssertion = true
            }
        }

        // A closed-lid preference must not force open displays to stay on.
        if displayHeld {
            if only.contains(.display) && !hasDisplayAssertion {
                var id: IOPMAssertionID = 0
                let result = IOPMAssertionCreateWithName(
                    kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                    IOPMAssertionLevel(kIOPMAssertionLevelOn),
                    AwakeRequests.displayName as CFString,
                    &id
                )
                if result == kIOReturnSuccess && id != 0 {
                    displayAssertionID = id
                    hasDisplayAssertion = true
                }
            }
        } else if hasDisplayAssertion {
            IOPMAssertionRelease(displayAssertionID)
            displayAssertionID = 0
            hasDisplayAssertion = false
        }
    }

    private func syncUserActivityTimer() {
        guard monitoringStarted else { return }
        userActivityTimer?.invalidate()
        userActivityTimer = nil
        guard external.keepOn || (isActive && (mode != .system || (isLidClosed && shouldKeepDisplayUnlockedWhileClosed))) else {
            releaseActivityPulse()
            return
        }
        declareUserActivityPulse()
        let timer = Timer(timeInterval: 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.declareUserActivityPulse()
            }
        }
        timer.tolerance = 4.0
        RunLoop.main.add(timer, forMode: .common)
        userActivityTimer = timer
    }

    @Published private(set) var activityAccepted: Bool?
    #if SKYLIGHT_TEST
    // State for a still image only. Never start the power manager or schedule a timer.
    func previewCountdown() {
        isActive = true
        remainingSeconds = 1799
        deadline = Date().addingTimeInterval(1799)
    }
    func previewActivity(_ accepted: Bool?) { activityAccepted = accepted }
    #endif
    var shouldPauseAutoLock: Bool { external.keepOn || profilePausesLock || profileKeepsDisplayOn ||
        (isLidClosed && shouldKeepDisplayUnlockedWhileClosed) }

    private func declareUserActivityPulse() {
        let keepUnlockedClosed = isLidClosed && shouldKeepDisplayUnlockedWhileClosed
        guard external.keepOn || (isActive && (mode != .system || keepUnlockedClosed)),
              (!isLidClosed || keepUnlockedClosed),
              !lockUnconfirmed,
              ((isActive && mode == .bright) || keepUnlockedClosed || CGDisplayIsAsleep(CGMainDisplayID()) == 0),
              Self.isScreenLocked() == false,
              !(idleLockActive && idleLock.sent), !systemSleeping else {
            if activityAccepted != nil { activityAccepted = nil }
            return
        }
        // Resets macOS idle screensaver & automatic lock timers without moving the cursor.
        var id = userActivityAssertionID
        let status = IOPMAssertionDeclareUserActivity(
            "Skylight Awake (Prevent Screen Lock)" as CFString,
            kIOPMUserActiveLocal,
            &id
        )
        let accepted = status == kIOReturnSuccess && id != 0
        if activityAccepted != accepted { activityAccepted = accepted }
        if accepted { userActivityAssertionID = id }
    }

    private func releaseActivityPulse() {
        if activityAccepted != nil { activityAccepted = nil }
        if userActivityAssertionID != 0 {
            IOPMAssertionRelease(userActivityAssertionID)
            userActivityAssertionID = 0
        }
    }

    private func releaseIOPMAssertions() {
        releaseActivityPulse()
        if hasSystemAssertion {
            IOPMAssertionRelease(systemAssertionID)
            systemAssertionID = 0
            hasSystemAssertion = false
        }
        if hasDisplayAssertion {
            IOPMAssertionRelease(displayAssertionID)
            displayAssertionID = 0
            hasDisplayAssertion = false
        }
    }

    // MARK: - Built-In Display Dimming (Closed-Lid & Idle) + Closed-Lid Display Sleep

    private func syncDisplayDimmingAndClosedLid(sample: Bool? = nil, cachedIdle: Double? = nil) {
        guard monitoringStarted, !external.phase.holdsPanel else { return }
        guard isActive else {
            if displayDimmer.isDimmed {
                displayDimmer.restore()
            }
            if isIdleDimmed { isIdleDimmed = false }
            didRequestDisplaySleepForClosedLid = false
            return
        }

        let lidClosed = sample ?? Self.readClamshellClosed() ?? isLidClosed
        let keepUnlockedClosed = lidClosed && shouldKeepDisplayUnlockedWhileClosed
        if keepScreenAwakeEnabled || keepUnlockedClosed || (idleDimBuiltInEnabled && !lidClosed) {
            didRequestDisplaySleepForClosedLid = false
            if lidClosed && (hasDisplayAssertion || keepUnlockedClosed) {
                // Closed-lid thermal/panel protection: immediately dim built-in backlight to 0%
                // without calling pmset displaysleepnow (which would trigger macOS display-off lock).
                displayDimmer.dim(to: 0.0, animated: false)
                if isIdleDimmed { isIdleDimmed = false }
            } else if !keepScreenAwakeEnabled && idleDimBuiltInEnabled && !lidClosed {
                // Priority 2: Dim only the built-in panel. System sleep and lock policies still apply.
                let idle = cachedIdle ?? effectiveIdle()
                let stage = Self.dimStage(idle: Self.dimIdle(idle, uptime: ProcessInfo.processInfo.systemUptime, restoredAt: restoredAt), timeout: idleDimTimeoutSeconds)
                if stage > 0 {
                    let applied = displayDimmer.dim(to: Float(idleDimTargetBrightness), animated: true, preview: stage == 1)
                        && displayDimmer.applied
                    if isIdleDimmed != applied { isIdleDimmed = applied }
                } else {
                    if displayDimmer.isDimmed {
                        displayDimmer.restore(animated: true)
                    }
                    if isIdleDimmed { isIdleDimmed = false }
                }
            } else {
                if displayDimmer.isDimmed {
                    displayDimmer.restore(animated: true)
                }
                if isIdleDimmed { isIdleDimmed = false }
            }
        } else {
            if displayDimmer.isDimmed {
                displayDimmer.restore(animated: !lidClosed)
            }
            if isIdleDimmed { isIdleDimmed = false }
            guard lidClosed else {
                didRequestDisplaySleepForClosedLid = false
                return
            }
            // Only sleep display backlight on lid close when lockOnLidOpen or idle-lock is desired;
            // when lockOnLidOpen is OFF, keepUnlockedClosed above dims backlight to 0% without locking.
            guard !stopOnClose, !didRequestDisplaySleepForClosedLid,
                  closedLidEnabled,
                  helperAuthorized,
                  ownsSleepSetting,
                  Self.hasExternalDisplayConnected() == false else {
                return
            }
            didRequestDisplaySleepForClosedLid = true
            let revision = sleepRevision
            sleepOverride.display(guardProcess) { [weak self] ok in
                if !ok, self?.sleepRevision == revision {
                    self?.helperError = L10n.t("未能确认内建屏幕已熄灭。", "Display sleep unconfirmed.")
                }
            }
        }
    }

    // MARK: - Privileged Closed-Lid Helper

    func refreshHelperStatus() async {
        guard !helperBusy else { return }
        if let existing = helperRefreshTask {
            await existing.value
            return
        }
        let task = Task { [weak self] in
            guard let self else { return }
            defer { self.helperRefreshTask = nil }
            self.authorizationRevision += 1
            let token = self.authorizationRevision
            let revision = self.sleepRevision
            let result = await Task.detached(priority: .utility) {
                let signed = LidAuthorization.identity != nil
                let legacy = LidAuthorization.legacyExists
                let status = LidAuthorization.service.status
                let helperReady = signed ? false : LidAuthorization.restrictedHelperReady
                let state = LidAuthorization.resolve(legacy: legacy, signed: signed, status: status, helperReady: helperReady)
                let installed = signed
                    ? (legacy || status == .enabled || status == .requiresApproval)
                    : (helperReady || legacy || LidAuthorization.restrictedHelperInstalledAny)
                let pm = AwakeCommandRunner.run("/usr/bin/pmset", ["-g"], timeout: 5)
                return (state, installed, pm.status == 0 ? LidService.disabled(pm.stdout) : nil)
            }.value
            guard !self.exiting, token == self.authorizationRevision, !self.helperBusy else { return }
            let previous = self.helperAuthorized
            self.authorization = result.0
            self.helperInstalled = result.1
            if self.authorization != .legacy { self.defaults.removeObject(forKey: "helperExpiry34") }
            if revision == self.sleepRevision, let disabled = result.2 {
                self.systemSleepDisabled = disabled
                self.diagnostics.revision += 1
            }
            if previous != self.helperAuthorized { self.reconcileClosedDisplay() }
            if previous && !self.helperAuthorized { self.clearClosedLidDisableSleep() }
            if !previous && self.helperAuthorized { self.authorizationError = "" }
            if !previous && self.helperAuthorized && self.isActive && self.closedLidEnabled && !self.stopOnClose { self.applyClosedLidPolicy() }
        }
        helperRefreshTask = task
        await task.value
    }

    func installClosedLidHelper() { changeAuthorization(remove: false) }
    func uninstallClosedLidHelper() { changeAuthorization(remove: true) }

    nonisolated private static func shellSingleQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\"'\"'") + "'"
    }

    nonisolated static func restrictedInstallScript(sourcePath: String, username: String) -> String? {
        guard username.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else { return nil }
        let quotedSrc = shellSingleQuote(sourcePath)
        let helperDir = LidAuthorization.restrictedHelperDir
        let helperDst = LidAuthorization.restrictedHelperPath
        let sudoersDst = LidAuthorization.sudoersPath
        return """
        set -eu
        for dir in /Library /private/etc /private/etc/sudoers.d; do
            [ ! -L "$dir" ] || exit 1
        done
        if [ -d /private/etc/sudoers.d ]; then
            [ "$(/usr/bin/stat -f %u /private/etc/sudoers.d)" = 0 ] || exit 1
            [ "$(( 0$(/usr/bin/stat -f %p /private/etc/sudoers.d) & 022 ))" = 0 ] || exit 1
        fi
        if [ -L \(helperDir) ]; then exit 1; fi
        if [ ! -d \(helperDir) ]; then
            /bin/mkdir -p -m 0755 \(helperDir)
            /usr/sbin/chown root:wheel \(helperDir)
        else
            [ "$(/usr/bin/stat -f %u \(helperDir))" = 0 ] || exit 1
            [ "$(( 0$(/usr/bin/stat -f %p \(helperDir)) & 022 ))" = 0 ] || exit 1
        fi
        for dir in /usr/local /usr/local/libexec; do
            [ ! -L "$dir" ] || exit 1
            if [ -d "$dir" ]; then
                [ "$(( 0$(/usr/bin/stat -f %p "$dir") & 002 ))" = 0 ] || exit 1
            fi
        done
        /bin/rm -f /usr/local/libexec/skylight-pmset
        tmp_bin="\(helperDst).tmp.$$"
        tmp_rule="/private/etc/sudoers.d/.skylight-pmset.tmp.$$"
        trap '/bin/rm -f "$tmp_bin" "$tmp_rule"' EXIT
        /bin/cp \(quotedSrc) "$tmp_bin"
        /usr/sbin/chown root:wheel "$tmp_bin"
        /bin/chmod 0755 "$tmp_bin"
        /bin/mv -f "$tmp_bin" \(helperDst)
        /usr/bin/printf '%s ALL=(root) NOPASSWD: %s\\n' '\(username)' '\(helperDst)' > "$tmp_rule"
        /usr/sbin/chown root:wheel "$tmp_rule"
        /bin/chmod 0440 "$tmp_rule"
        /usr/sbin/visudo -cf "$tmp_rule" >/dev/null
        /bin/mv -f "$tmp_rule" \(sudoersDst)
        """
    }

    private func changeAuthorization(remove: Bool) {
        guard !helperBusy, !exiting, remove || !stopOnClose else { return }
        helperBusy = true
        authorizationError = ""
        authorizationRevision += 1
        sleepRevision += 1
        sleepWritePending = false
        let lease = sleepOverride
        let signed = LidAuthorization.identity != nil
        Task {
            let failure = L10n.t("未能确认恢复休眠，已保留授权。", "Restore unconfirmed. Authorization retained.")
            if signed {
                let error = await Task.detached(priority: .userInitiated) { () -> String? in
                    LidAuthorization.prepare(restore: lease.restore, legacy: { LidAuthorization.legacyExists },
                                             read: Self.sleepDisabled, clean: {
                        // Only remove known legacy/restricted helper files before registering SMAppService.
                        let script = """
                        set -eu
                        if [ -L /private/etc/sudoers.d ]; then exit 1; fi
                        if [ -d /private/etc/sudoers.d ]; then
                            [ "$(/usr/bin/stat -f %u /private/etc/sudoers.d)" = 0 ] || exit 1
                            [ "$(( 0$(/usr/bin/stat -f %p /private/etc/sudoers.d) & 022 ))" = 0 ] || exit 1
                        fi
                        for dir in /usr/local /usr/local/libexec; do
                            [ ! -L "$dir" ] || exit 1
                            if [ -d "$dir" ]; then
                                [ "$(( 0$(/usr/bin/stat -f %p "$dir") & 002 ))" = 0 ] || exit 1
                            fi
                        done
                        if [ ! -L /Library/PrivilegedHelperTools ] && [ -d /Library/PrivilegedHelperTools ]; then
                            [ "$(/usr/bin/stat -f %u /Library/PrivilegedHelperTools)" = 0 ] || exit 1
                            [ "$(( 0$(/usr/bin/stat -f %p /Library/PrivilegedHelperTools) & 022 ))" = 0 ] || exit 1
                            /bin/rm -f /Library/PrivilegedHelperTools/local.daikin.air.ha-menu.pmset
                        fi
                        /bin/rm -f /private/etc/sudoers.d/skylight-pmset /usr/local/libexec/skylight-pmset
                        """
                        return Self.runAdminShellScript(script)
                    }, failure: failure)
                }.value
                if let error { authorizationError = error }
                else {
                    ownsSleepSetting = false
                    let service = LidAuthorization.service
                    do {
                        switch LidAuthorization.change(remove: remove, status: service.status) {
                        case .unregister: try await service.unregister()
                        case .register: try service.register()
                        case .settings, .none: break
                        }
                        if !remove && service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
                    } catch { authorizationError = error.localizedDescription }
                }
            } else {
                // Unsigned / Ad-hoc build backend: hardened restricted helper + single-user sudoers rule.
                let error = await Task.detached(priority: .userInitiated) { () -> String? in
                    guard lease.restore() else { return failure }
                    guard Self.sleepDisabled() == false else { return failure }
                    if remove {
                        let removeScript = """
                        set -eu
                        if [ -L /private/etc/sudoers.d ]; then exit 1; fi
                        if [ -d /private/etc/sudoers.d ]; then
                            [ "$(/usr/bin/stat -f %u /private/etc/sudoers.d)" = 0 ] || exit 1
                            [ "$(( 0$(/usr/bin/stat -f %p /private/etc/sudoers.d) & 022 ))" = 0 ] || exit 1
                        fi
                        for dir in /usr/local /usr/local/libexec; do
                            [ ! -L "$dir" ] || exit 1
                            if [ -d "$dir" ]; then
                                [ "$(( 0$(/usr/bin/stat -f %p "$dir") & 002 ))" = 0 ] || exit 1
                            fi
                        done
                        if [ ! -L /Library/PrivilegedHelperTools ] && [ -d /Library/PrivilegedHelperTools ]; then
                            [ "$(/usr/bin/stat -f %u /Library/PrivilegedHelperTools)" = 0 ] || exit 1
                            [ "$(( 0$(/usr/bin/stat -f %p /Library/PrivilegedHelperTools) & 022 ))" = 0 ] || exit 1
                            /bin/rm -f /Library/PrivilegedHelperTools/local.daikin.air.ha-menu.pmset
                        fi
                        /bin/rm -f /private/etc/sudoers.d/skylight-pmset /usr/local/libexec/skylight-pmset
                        """
                        return Self.runAdminShellScript(removeScript)
                    } else {
                        guard let bundled = LidAuthorization.bundledPmsetURL,
                              FileManager.default.isExecutableFile(atPath: bundled.path),
                              let expected = LidAuthorization.expectedPmsetSHA256,
                              LidAuthorization.sha256(ofFile: bundled.path) == expected else {
                            return L10n.t("安装包内缺少合盖助手或校验失败，请重新下载应用。",
                                          "Bundled lid helper is missing or failed integrity check.")
                        }
                        guard let script = Self.restrictedInstallScript(sourcePath: bundled.path, username: NSUserName()) else {
                            return L10n.t("当前系统用户名格式不支持自动授权。",
                                          "Current username format is not supported for automatic authorization.")
                        }
                        if let err = Self.runAdminShellScript(script) { return err }
                        return LidAuthorization.restrictedHelperReady
                            ? nil
                            : L10n.t("授权安装未完成或校验未通过，请重试。", "Helper installation could not be verified.")
                    }
                }.value
                if let error { authorizationError = error }
                else { ownsSleepSetting = false }
            }
            let wasAuthorized = helperAuthorized
            helperBusy = false
            await refreshHelperStatus()
            if wasAuthorized && helperAuthorized && isActive && closedLidEnabled && !stopOnClose && !ownsSleepSetting {
                applyClosedLidPolicy()
            }
        }
    }

    private func applyClosedLidPolicy() {
        guard isActive, !helperBusy, !exiting else { return }
        guard closedLidEnabled && !stopOnClose else {
            clearClosedLidDisableSleep()
            return
        }
        guard helperAuthorized else { return }
        setSleepOverride(true)
    }

    private func clearClosedLidDisableSleep() {
        setSleepOverride(false)
    }

    private func setSleepOverride(_ enabled: Bool) {
        guard !exiting else { return }
        #if SKYLIGHT_TEST
        if !monitoringStarted { return }
        #endif
        sleepRevision += 1
        let revision = sleepRevision
        sleepWritePending = true
        sleepOverride.submit(enabled, ownership: { [weak self] owned in
            guard let self, !self.exiting else { return }
            self.ownsSleepSetting = owned
        }) { [weak self] state in
            guard let self, self.sleepRevision == revision, !self.exiting else { return }
            self.sleepWritePending = false
            self.diagnostics.revision += 1
            if let state { self.systemSleepDisabled = state }
            if enabled && state != true && self.isActive {
                self.authorizationError = L10n.t("合盖助手未响应，请检查后台服务。", "Check the lid background service.")
                Task { await self.refreshHelperStatus() }
                return
            }
            guard let state, !enabled || state else {
                self.helperError = L10n.t("无法确认系统睡眠设置，请检查授权。", "Cannot verify sleep settings. Check authorization.")
                return
            }
            if enabled && self.ownsSleepSetting {
                self.helperError = ""
                self.authorizationError = ""
                self.syncDisplayDimmingAndClosedLid()
            }
        }
    }

    nonisolated private static func sleepDisabled() -> Bool? {
        let pm = AwakeCommandRunner.run("/usr/bin/pmset", ["-g"], timeout: 4)
        return pm.status == 0 ? parseSleepDisabled(pm.stdout) : nil
    }

    nonisolated static func parseSleepDisabled(_ output: String) -> Bool? {
        LidService.disabled(output)
    }

    nonisolated private static func runAdminShellScript(_ script: String) -> String? {
        let escaped = script
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
        let appleScriptSource = "do shell script \"\(escaped)\" with administrator privileges"
        let res = AwakeCommandRunner.run("/usr/bin/osascript", ["-e", appleScriptSource], timeout: 120)
        if res.status == 0 {
            return nil
        }
        let msg = res.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        return msg.isEmpty ? L10n.t("授权失败（退出码 \(res.status)）。", "Authorization failed (exit \(res.status)).") : msg
    }

    // MARK: - Countdown Timer

    private func rescheduleTimer() {
        stopCountdownTimer()
        if stopOnClose { remainingSeconds = nil; return }
        guard let duration = configuredDurationSeconds else {
            deadline = nil
            remainingSeconds = nil
            return
        }
        deadline = Date().addingTimeInterval(TimeInterval(duration))
        remainingSeconds = duration

        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.tickCountdown()
            }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        countdownTimer = timer
    }

    private func tickCountdown() {
        guard isActive, let deadline else {
            stopCountdownTimer()
            return
        }
        let left = Int(ceil(deadline.timeIntervalSinceNow))
        if left <= 0 {
            remainingSeconds = 0
            setActive(false, source: .timer)
        } else {
            remainingSeconds = left
        }
    }

    private func stopCountdownTimer() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        deadline = nil
    }

    // MARK: - Caps Lock, Input Source, & Clamshell Monitors

    private func syncInitialCapsLockIfNeeded() async {
        if isCapsLockTriggerActive && readCurrentHardwareCapsLock() {
            setActive(true, source: .capsLock)
        }
    }

    // kIOPMMessageClamshellStateChange is a C macro unavailable in Swift.
    // Bit zero is the actual switch, bit one only describes sleep policy.
    nonisolated static func isCloseEvent(_ message: UInt32, bits: Int) -> Bool {
        message == 0xe0034100 && bits & 1 != 0
    }

    nonisolated static func clamshellEventState(_ message: UInt32, bits: Int) -> Bool? {
        guard message == 0xe0034100 else { return nil }
        return (bits & 1) != 0
    }

    func receiveLidSample(_ closed: Bool?) {
        if closed == true { external.lidClosed() }
        if closed == false && external.phase == .failed { external.recoverOrCheck() }
        if isActive && stopOnClose && closed == true {
            setActive(false)
            return
        }
        guard let closed else { return }
        let opened = lidTracker.opened(on: closed)
        let changed = isLidClosed != closed
        if changed {
            isLidClosed = closed
        }
        guard monitoringStarted, isActive else { return }
        if changed {
            syncIOPMAssertions()
            syncUserActivityTimer()
            syncDisplayDimmingAndClosedLid(sample: closed)
        }
        if opened && lockOnLidOpen {
            requestScreenLock(checkPlayback: false)
        }
    }

    private func observeLid() {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return }
        defer { IOObjectRelease(root) }
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        let status = IOServiceAddInterestNotification(port, root, kIOGeneralInterest, { context, _, message, value in
            guard let context, let closed = AwakeManager.clamshellEventState(message, bits: Int(bitPattern: value)) else { return }
            let manager = Unmanaged<AwakeManager>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { manager.receiveLidSample(closed) }
        }, Unmanaged.passUnretained(self).toOpaque(), &lidNotification)
        guard status == KERN_SUCCESS else { IONotificationPortDestroy(port); return }
        lidPort = port
        IONotificationPortSetDispatchQueue(port, .main)
    }

    private func setupMonitors() {
        observeLid()
        activationObserver = NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in
                Task { @MainActor in
                    if self?.authorization == .pending { await self?.refreshHelperStatus() }
                    self?.refreshLockAlertStatus()
                }
            }
        settingsObserver = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didDeactivateApplicationNotification)
            .sink { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier == "com.apple.systempreferences" else { return }
                Task { @MainActor in await self?.refreshHelperStatus() }
            }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.systemSleeping = false
                self.pollHardwareState()
                self.syncHotspotTimer()
                self.diagnostics.didWake()
            }
        }
        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.systemSleeping = true
                self.activityAccepted = nil
                self.diagnostics.willSleep(hotspot: self.hotspot.status)
                self.syncHotspotTimer()
                self.external.stop()
                guard self.isActive else { return }
                let closed = Self.readClamshellClosed() == true
                if closed {
                    self.lidTracker.closed = true
                    self.isLidClosed = true
                }
                if self.stopOnClose && closed {
                    self.setActive(false)
                }
            }
        }
        let capsLockKeyCode = UInt16(kVK_CapsLock)
        globalFlagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            guard event.keyCode == capsLockKeyCode else { return }
            Task { @MainActor in
                self?.handleCapsLockObservedChange()
            }
        }
        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            if event.keyCode == capsLockKeyCode {
                Task { @MainActor in
                    self?.handleCapsLockObservedChange()
                }
            }
            return event
        }

        // Observe CJK / keyboard input-source changes so macOS clearing Caps Lock during
        // Chinese/English switching does not accidentally turn off Awake.
        let inputSourceNotification = Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String)
        inputSourceObserver = DistributedNotificationCenter.default().addObserver(
            forName: inputSourceNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleInputSourceChanged()
            }
        }

        scheduleMonitor()
    }

    private func scheduleMonitor() {
        // When Awake and Caps Lock trigger are both off and IOPS notifications are active, stop polling completely.
        if !isActive && !isCapsLockTriggerActive && !ownsSleepSetting && powerSource != nil {
            monitorTimer?.invalidate()
            monitorTimer = nil
            return
        }
        let interval: Double
        if isCapsLockTriggerActive {
            interval = 0.25
        } else if isActive && (stopOnClose || lockOnLidOpen || closedLidEnabled || keepScreenAwakeEnabled || idleDimBuiltInEnabled) {
            interval = 0.5
        } else if isActive || ownsSleepSetting {
            interval = 1.0
        } else {
            interval = 3.0
        }
        if monitorTimer?.isValid == true && monitorTimer?.timeInterval == interval { return }
        monitorTimer?.invalidate()
        let monitor = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pollHardwareState()
            }
        }
        monitor.tolerance = min(0.25, interval * 0.2)
        RunLoop.main.add(monitor, forMode: .common)
        monitorTimer = monitor
    }

    private func handleInputSourceChanged() {
        let now = ProcessInfo.processInfo.systemUptime
        guard isCapsLockTriggerActive,
              isActive,
              !secureInputOverrideActive,
              now >= suppressInputSourceRecoveryUntil else { return }
        cancelPendingCapsLockOff()
        scheduleInputSourceRecovery()
    }

    private func scheduleInputSourceRecovery() {
        pendingInputSourceRecoveryWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.pendingInputSourceRecoveryWorkItem = nil
                guard self.isActive,
                      self.isCapsLockTriggerActive,
                      !self.secureInputOverrideActive,
                      ProcessInfo.processInfo.systemUptime >= self.suppressInputSourceRecoveryUntil else { return }
                let physicalOn = self.readCurrentHardwareCapsLock()
                guard !physicalOn else { return }
                self.suppressCapsLockEventsUntil = ProcessInfo.processInfo.systemUptime + 0.8
                self.capsLockWriter.requestSet(true) { [weak self] _ in
                    guard let self else { return }
                    self.lastCapsLockState = self.readCurrentHardwareCapsLock()
                }
            }
        }
        pendingInputSourceRecoveryWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: item)
    }

    private func cancelPendingInputSourceRecovery() {
        pendingInputSourceRecoveryWorkItem?.cancel()
        pendingInputSourceRecoveryWorkItem = nil
    }

    private func cancelPendingCapsLockOff() {
        pendingCapsLockOffWorkItem?.cancel()
        pendingCapsLockOffWorkItem = nil
    }

    private func handleCapsLockObservedChange() {
        guard isCapsLockTriggerActive else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now >= suppressCapsLockEventsUntil, !secureInputOverrideActive else {
            lastCapsLockState = readCurrentHardwareCapsLock()
            return
        }
        let current = readCurrentHardwareCapsLock()
        guard current != lastCapsLockState else { return }
        lastCapsLockState = current

        if current {
            cancelPendingCapsLockOff()
            suppressInputSourceRecoveryUntil = now + 0.5
            setActive(true, source: .capsLock)
        } else {
            handleExternalOrPhysicalCapsLockOff()
        }
    }

    private func handleExternalOrPhysicalCapsLockOff() {
        guard isActive else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let lidClosed = (Self.readClamshellClosed() == true)

        // While lid is closed, built-in keyboard cannot be pressed — treat Caps Lock OFF
        // as an external remote sync turn-off and re-assert ON if guard is enabled.
        if preventCapsLockSyncOff && lidClosed && now >= recentExplicitUserActionUntil {
            suppressCapsLockEventsUntil = now + 0.8
            capsLockWriter.requestSet(true) { [weak self] ok in
                guard let self else { return }
                self.lastCapsLockState = self.readCurrentHardwareCapsLock()
                if !ok {
                    self.scheduleDebouncedCapsLockOff()
                }
            }
            return
        }

        // 350ms debounce protects against transient CJK input-source glitches.
        scheduleDebouncedCapsLockOff()
    }

    private func scheduleDebouncedCapsLockOff() {
        guard pendingCapsLockOffWorkItem == nil else { return }
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.pendingCapsLockOffWorkItem = nil
                guard self.isActive, !self.secureInputOverrideActive else { return }
                if self.pendingInputSourceRecoveryWorkItem != nil { return }
                if self.readCurrentHardwareCapsLock() == false {
                    self.setActive(false, source: .capsLock)
                }
            }
        }
        pendingCapsLockOffWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    private func pollHardwareState() {
        let uptime = ProcessInfo.processInfo.systemUptime
        checkLease(uptime)
        if uptime - lastPowerRead >= (powerSource == nil ? 3 : 30) {
            lastPowerRead = uptime
            updatePower()
        }
        guard isActive || isCapsLockTriggerActive else {
            lidTracker.closed = nil
            return
        }
        let lidState = Self.readClamshellClosed()
        if lidState == true { external.lidClosed() }
        if lidState == false && isLidClosed && external.phase == .failed { external.recoverOrCheck() }
        if isActive {
            let heat = ProcessInfo.processInfo.thermalState
            if heat == .critical || (heat == .serious && (lidState ?? isLidClosed)) {
                setActive(false)
                helperError = L10n.t("温度过高，已关闭常醒。请保持通风。", "Awake stopped due to heat. Ensure adequate ventilation.")
                return
            }
            if stopOnClose && lidState == true { setActive(false); return }
        }
        // A missed hardware sample does not mean the lid was opened.
        if let nowClosed = lidState, nowClosed != isLidClosed {
            isLidClosed = nowClosed
            if isActive {
                syncIOPMAssertions()
                syncUserActivityTimer()
            }
        }
        // Compute effectiveIdle once per tick when needed by dimming or idle-lock.
        let needsIdle = isActive && ((mode == .lock) || (!external.phase.holdsPanel && !keepScreenAwakeEnabled && idleDimBuiltInEnabled && !isLidClosed))
        let sharedIdle: Double? = needsIdle ? effectiveIdle() : nil

        // Evaluate dimming only while active.
        if isActive {
            syncDisplayDimmingAndClosedLid(sample: isLidClosed, cachedIdle: sharedIdle)
        }

        // Lid-open lock: trigger only on a verified closed -> open transition while unlocked.
        let opened = lidTracker.opened(on: lidState)
        let due = isActive && mode == .lock &&
            idleLock.due(idle: sharedIdle ?? effectiveIdle(), seconds: lockSeconds)
        if isActive && ((opened && lockOnLidOpen) || due) {
            requestScreenLock(checkPlayback: !(opened && lockOnLidOpen))
        }

        // Silent Accessibility trust refresh + tap health check
        if preventUppercaseEnabled && isCapsLockTriggerActive {
            let trusted = AXIsProcessTrusted()
            if trusted != accessibilityGranted {
                accessibilityGranted = trusted
                updateUppercaseTap()
            } else if isActive && trusted && !dedicatedTap.isActive {
                updateUppercaseTap()
            }
        }

        // Secure Input (password field) check fallback
        if isActive && preventUppercaseEnabled && isCapsLockTriggerActive {
            syncSecureInputCapsLockOverride()
        }

        // Catch hardware Caps Lock changes missed by event monitors
        if isCapsLockTriggerActive
            && !secureInputOverrideActive
            && ProcessInfo.processInfo.systemUptime >= suppressCapsLockEventsUntil {
            let current = readCurrentHardwareCapsLock()
            if current != lastCapsLockState {
                lastCapsLockState = current
                if current {
                    cancelPendingCapsLockOff()
                    setActive(true, source: .capsLock)
                } else {
                    handleExternalOrPhysicalCapsLockOff()
                }
            }
        }
    }

    private var systemSleeping = false

    private func syncHotspotTimer() {
        guard monitoringStarted, !exiting else { return }
        hotspot.setEnabled(isActive && keepHotspotEnabled && !systemSleeping)
    }

    // MARK: - Lifecycle & POSIX Signal Cleanup

    private func setupLifecycleAndSignalCleanup() {
        let term = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.cleanupSynchronouslyOnExit()
            }
        }
        let powerOff = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willPowerOffNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.cleanupSynchronouslyOnExit()
            }
        }
        lifecycleObservers = [term, powerOff]

        // Handle SIGINT / SIGTERM (e.g. `pkill Skylight`) so sleep & brightness are ALWAYS restored.
        signal(SIGINT, SIG_IGN)
        signal(SIGTERM, SIG_IGN)
        for sig in [SIGINT, SIGTERM] {
            let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            src.setEventHandler {
                MainActor.assumeIsolated { NSApp.terminate(nil) }
            }
            src.resume()
            signalSources.append(src)
        }
    }

    private func cleanupSynchronouslyOnExit() {
        exiting = true
        diagnostics.shutdown()
        for token in screenObservers { NSWorkspace.shared.notificationCenter.removeObserver(token) }
        keyboardObserver = nil
        external.shutdown()
        keyboard.shutdown()
        if lidNotification != 0 { IOObjectRelease(lidNotification); lidNotification = 0 }
        if let lidPort { IONotificationPortDestroy(lidPort); self.lidPort = nil }
        settingsObserver = nil
        activationObserver = nil
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        if let sleepObserver { NSWorkspace.shared.notificationCenter.removeObserver(sleepObserver) }
        lockCheck?.cancel()
        sampleTask?.cancel()
        if let powerSource { CFRunLoopSourceInvalidate(powerSource) }
        powerSource = nil
        powerObserver = nil
        sleepRevision += 1
        stopCountdownTimer()
        cancelPendingCapsLockOff()
        cancelPendingInputSourceRecovery()
        hotspot.setEnabled(false)
        monitorTimer?.invalidate()
        userActivityTimer?.invalidate()
        userActivityTimer = nil
        if let obs = inputSourceObserver {
            DistributedNotificationCenter.default().removeObserver(obs)
            inputSourceObserver = nil
        }
        dedicatedTap.stop()
        secureFocusWatcher.stop()
        hotkeyController.unregister()
        defaults.set(false, forKey: Keys.secureInputOverrideActive)

        // Restore built-in display brightness BEFORE releasing assertions or re-enabling sleep.
        if displayDimmer.isDimmed {
            displayDimmer.restore()
        }
        isIdleDimmed = false
        releaseIOPMAssertions()
        if !sleepOverride.restore() { NSLog("Skylight could not restore sleep settings") }
    }

    // MARK: - Low-level System Readers

    private func readCurrentHardwareCapsLock() -> Bool {
        capsLockReader.currentState() ?? Self.readFallbackCapsLock()
    }

    private static func readUserIdleSeconds() -> TimeInterval {
        guard let anyEvent = CGEventType(rawValue: ~0) else { return 0 }
        return CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyEvent)
    }

    private static func readFallbackCapsLock() -> Bool {
        CGEventSource.flagsState(.hidSystemState).contains(.maskAlphaShift)
    }

    private static func readClamshellClosed() -> Bool? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard let prop = IORegistryEntryCreateCFProperty(service, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() else {
            return nil
        }
        return prop as? Bool
    }

    private static func hasExternalDisplayConnected() -> Bool? {
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(displays.count), &displays, &count) == .success else {
            return nil
        }
        return displays.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
    }

    private static func isScreenLocked() -> Bool? {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return nil }
        guard (session[kCGSessionOnConsoleKey as String] as? NSNumber)?.boolValue == true else { return nil }
        return (session["CGSSessionScreenIsLocked"] as? NSNumber)?.boolValue ?? false
    }

    private func requestScreenLock(checkPlayback: Bool) {
        lockCheck?.cancel()
        lockCheck = Task { [weak self] in
            for _ in 0..<2 {
                guard !Task.isCancelled, self?.isActive == true else { return }
                if checkPlayback, let owner = self {
                    var playing = false
                    if owner.protectVideo {
                        owner.sampleTask?.cancel(); owner.sampleTask = nil
                        playing = await Task.detached(priority: .userInitiated) { PlaybackIdle.playing() }.value
                    }
                    guard !Task.isCancelled, owner.isActive, owner.mode == .lock else { return }
                    let raw = Self.readUserIdleSeconds()
                    let idle = owner.protectVideo ? owner.playback.elapsed(raw: raw,
                        now: ProcessInfo.processInfo.systemUptime, threshold: Double(owner.lockSeconds),
                        force: true) { playing } : raw
                    guard idle.isFinite, idle >= Double(owner.lockSeconds) else {
                        owner.idleLock = IdleLock()
                        return
                    }
                }
                self?.releaseActivityPulse()
                if let locked = Self.isScreenLocked() {
                    if locked { self?.lockUnconfirmed = false; return }
                    Self.lockScreenImmediately()
                }
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                guard !Task.isCancelled, self?.isActive == true else { return }
                if Self.isScreenLocked() == true { self?.lockUnconfirmed = false; return }
                if Self.readUserIdleSeconds() < 1 { break }
            }
            guard !Task.isCancelled else { return }
            self?.lockUnconfirmed = true
            let content = UNMutableNotificationContent()
            content.sound = .default
            content.title = L10n.t("未能确认锁屏", "Lock not confirmed")
            content.body = L10n.t("请按 ⌃⌘Q 手动锁屏。", "Press ⌃⌘Q to lock manually.")
            do { try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "awake-lock", content: content, trigger: nil)) }
            catch { self?.lockAlertsUnavailable = true }
        }
    }

    private static func lockScreenImmediately() {
        typealias LockFunc = @convention(c) () -> Void
        if let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/login", RTLD_LAZY | RTLD_LOCAL) {
            defer { dlclose(handle) }
            if let sym = dlsym(handle, "SACLockScreenImmediate") {
                unsafeBitCast(sym, to: LockFunc.self)()
                return
            }
        }
        Task.detached {
            _ = AwakeCommandRunner.run("/usr/bin/pmset", ["displaysleepnow"], timeout: 5)
        }
    }
}

extension AwakeManager {
    var backupTimers: BackupSettings.Awake {
        .init(mains: .init(profiles[false]!), battery: .init(profiles[true]!), keyboard: followKeyboardLight)
    }

    func restoreTimers(_ settings: BackupSettings.Awake) {
        for battery in [false, true] {
            let timer = battery ? settings.battery : settings.mains
            guard var profile = profiles[battery] else { continue }
            profile.timerPreset = timer.preset
            profile.customMinutes = timer.minutes
            profile.protectVideo = timer.video
            profile.showMenuBarLED = timer.led
            save(profile, for: battery)
        }
        followKeyboardLight = settings.keyboard
    }
}
