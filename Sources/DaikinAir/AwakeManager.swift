import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Combine
import CoreGraphics
import Darwin
import Foundation
import IOKit
import IOKit.hidsystem
import IOKit.pwr_mgt
import SystemConfiguration

enum AwakeIdleTimeUnit: String, CaseIterable, Identifiable {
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

enum AwakeShortcutMode: String, CaseIterable, Identifiable {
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

enum AwakeTimerPreset: String, CaseIterable, Identifiable {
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

    func append(_ chunk: Data) {
        lock.lock()
        defer { lock.unlock() }
        data.append(chunk)
    }

    func string() -> String {
        lock.lock()
        defer { lock.unlock() }
        return String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}

private enum AwakeCommandRunner {
    struct Output {
        let status: Int32
        let stdout: String
        let stderr: String
    }

    nonisolated static func run(_ executable: String, _ arguments: [String], timeout: TimeInterval? = 10) -> Output {
        let process = Process()
        let outPipe = Pipe()
        let errPipe = Pipe()
        let outBuffer = AwakeOutputBuffer()
        let errBuffer = AwakeOutputBuffer()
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

    func requestSet(_ target: Bool, completion: @escaping @MainActor (Bool) -> Void) {
        queue.addOperation {
            let ok = Self.setConfirmed(target)
            Task { @MainActor in
                completion(ok)
            }
        }
    }
}

// MARK: - Dedicated Caps Lock Event Tap (Prevent All-Caps Typing)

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
                return instance.handle(type: type, event: event)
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
        stop()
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
        stop()
    }

    func start() {
        if workspaceObserver == nil {
            workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.attachToFrontmost()
                self?.onChange()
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
private final class BuiltInDisplayDimmer {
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
    private var isRestoring = false
    private var fadeTimer: Timer?

    var isDimmed: Bool { savedBrightness != nil }

    init() {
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
        if let saved = UserDefaults.standard.object(forKey: Self.savedBrightnessKey) as? NSNumber {
            let val = saved.floatValue
            if val.isFinite {
                self.savedBrightness = min(max(val, 0), 1)
            }
        }
    }

    deinit {
        fadeTimer?.invalidate()
        if let handle {
            dlclose(handle)
        }
    }

    /// Lowers only the built-in display to `target` (0.0...1.0), preserving the
    /// original pre-dimmed brightness across transitions (e.g. idle -> closed-lid).
    /// When `animated` is true, runs a ~0.85s perceptual cubic ease-out fade that can
    /// be interrupted immediately on user input.
    @discardableResult
    func dim(to target: Float, animated: Bool = false) -> Bool {
        let clampedTarget = min(max(target, 0), 1)

        // If already settled at (or animating toward) this exact dim target, no-op.
        if !isRestoring, let activeTarget, abs(activeTarget - clampedTarget) < 0.002, savedBrightness != nil {
            return true
        }

        let startBrightness: Float
        if savedBrightness == nil {
            guard let current = readBuiltInBrightness() else { return false }
            let clampedCurrent = min(max(current, 0), 1)
            // Never brighten the screen if user already dimmed it below target.
            if clampedTarget > 0.001 && clampedTarget >= clampedCurrent - 0.005 {
                return true
            }
            savedBrightness = clampedCurrent
            UserDefaults.standard.set(clampedCurrent, forKey: Self.savedBrightnessKey)
            startBrightness = clampedCurrent
        } else {
            startBrightness = lastWrittenBrightness ?? readBuiltInBrightness() ?? savedBrightness ?? clampedTarget
        }

        cancelFadeTimer()
        isRestoring = false
        activeTarget = clampedTarget

        if !animated || abs(startBrightness - clampedTarget) < 0.005 {
            guard writeBuiltInBrightness(clampedTarget) else {
                if lastWrittenBrightness == nil {
                    savedBrightness = nil
                    activeTarget = nil
                    UserDefaults.standard.removeObject(forKey: Self.savedBrightnessKey)
                }
                return false
            }
            lastWrittenBrightness = clampedTarget
            return true
        }

        startFade(from: startBrightness, to: clampedTarget, duration: 0.85, easing: .perceptualDim) { [weak self] in
            self?.lastWrittenBrightness = clampedTarget
        }
        return true
    }

    /// Restores the built-in display to its saved pre-dimmed brightness.
    /// Pass `animated: false` for synchronous shutdown / crash recovery.
    @discardableResult
    func restore(animated: Bool = false) -> Bool {
        guard let restoreValue = savedBrightness else { return true }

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
                self.savedBrightness = nil
                self.activeTarget = nil
                self.lastWrittenBrightness = nil
                UserDefaults.standard.removeObject(forKey: Self.savedBrightnessKey)
            }
            return true
        }

        return finishImmediateRestore(to: restoreValue)
    }

    private func finishImmediateRestore(to restoreValue: Float) -> Bool {
        cancelFadeTimer()
        isRestoring = false
        guard writeBuiltInBrightness(restoreValue) else { return false }
        savedBrightness = nil
        activeTarget = nil
        lastWrittenBrightness = nil
        UserDefaults.standard.removeObject(forKey: Self.savedBrightnessKey)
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
        completion: @escaping @MainActor () -> Void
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
                if self.writeBuiltInBrightness(value) {
                    self.lastWrittenBrightness = value
                }
                if t >= 1.0 {
                    self.cancelFadeTimer()
                    _ = self.writeBuiltInBrightness(endValue)
                    self.lastWrittenBrightness = endValue
                    completion()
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
        guard let getBrightness, let id = builtInDisplayID() else { return nil }
        cachedBuiltInID = id
        var value: Float = 0
        guard getBrightness(id, &value) == 0, value.isFinite else { return nil }
        return value
    }

    private func writeBuiltInBrightness(_ brightness: Float) -> Bool {
        guard let setBrightness, let id = cachedBuiltInID ?? builtInDisplayID() else { return false }
        return setBrightness(id, min(max(brightness, 0), 1)) == 0
    }
}

// MARK: - Zero-Subprocess Hotspot Route Reader (SystemConfiguration)

private enum HotspotRouteInspector {
    private static let knownGateways: Set<String> = [
        "172.20.10.1",  // iPhone / iPad Personal Hotspot
        "192.168.43.1", // Android Personal Hotspot
        "192.168.137.1" // Windows / USB Hotspot
    ]
    private static let knownPrefixes = [
        "172.20.10.",
        "192.168.43.",
        "192.168.137."
    ]

    nonisolated static func currentHotspotGateway() -> String? {
        guard let store = SCDynamicStoreCreate(nil, "Skylight" as CFString, nil, nil),
              let global = SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4" as CFString) as? [String: Any],
              let gateway = global["Router"] as? String,
              let interface = global["PrimaryInterface"] as? String,
              let ifaceDict = SCDynamicStoreCopyValue(store, "State:/Network/Interface/\(interface)/IPv4" as CFString) as? [String: Any],
              let addresses = ifaceDict["Addresses"] as? [String],
              let localIP = addresses.first else {
            return nil
        }
        guard knownGateways.contains(gateway),
              knownPrefixes.contains(where: { localIP.hasPrefix($0) }) else {
            return nil
        }
        return gateway
    }
}

// MARK: - Carbon Global Hotkey Controller (Lazy + Suspend + Rollback)

private final class GlobalHotkeyController {
    private static let signature: OSType = 0x534B4C54 // 'SKLT'
    private static let hotKeyIDValue: UInt32 = 1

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
        unregister()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
        }
    }
}

// MARK: - Main AwakeManager Engine

@MainActor
final class AwakeManager: ObservableObject {
    static let installedHelperPath = "/usr/local/libexec/skylight-pmset"
    static let sudoersPath = "/etc/sudoers.d/skylight-pmset"

    enum ToggleSource {
        case ui
        case notch
        case capsLock
        case hotkey
        case timer
    }

    // Live runtime state
    @Published private(set) var isActive = false
    @Published private(set) var helperAuthorized = false
    @Published private(set) var helperSupportsDisplaySleep = false
    @Published private(set) var systemSleepDisabled = false
    @Published private(set) var helperBusy = false
    @Published var helperError = ""
    @Published var hotkeyError = ""
    @Published private(set) var accessibilityGranted = AXIsProcessTrusted()
    @Published private(set) var uppercaseTapActive = false
    @Published private(set) var isLidClosed = false
    @Published private(set) var remainingSeconds: Int? = nil
    @Published private(set) var hotspotGateway: String? = nil
    @Published private(set) var isIdleDimmed = false
    @Published var isRecordingHotkey = false

    // Persisted user preferences
    @Published var timerPreset: AwakeTimerPreset {
        didSet {
            defaults.set(timerPreset.rawValue, forKey: Keys.timerPreset)
            if isActive {
                rescheduleTimer()
            } else {
                remainingSeconds = configuredDurationSeconds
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
                    remainingSeconds = clamped * 60
                }
            }
        }
    }

    @Published var closedLidEnabled: Bool {
        didSet {
            defaults.set(closedLidEnabled, forKey: Keys.closedLidEnabled)
            if isActive {
                applyClosedLidPolicy()
                syncDisplayDimmingAndClosedLid()
            }
        }
    }

    @Published var keepScreenAwakeEnabled: Bool {
        didSet {
            defaults.set(keepScreenAwakeEnabled, forKey: Keys.keepScreenAwakeEnabled)
            if keepScreenAwakeEnabled {
                didRequestDisplaySleepForClosedLid = false
            }
            if isActive {
                if !keepScreenAwakeEnabled && displayDimmer.isDimmed {
                    displayDimmer.restore(animated: !isLidClosed)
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
            if !idleDimBuiltInEnabled && isIdleDimmed {
                if !isLidClosed {
                    displayDimmer.restore(animated: true)
                }
                isIdleDimmed = false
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
            if isIdleDimmed && !isLidClosed {
                displayDimmer.dim(to: Float(clamped), animated: false)
            }
        }
    }

    @Published var idleDimDelayText: String {
        didSet {
            let filtered = idleDimDelayText.filter(\.isNumber)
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

    private let defaults = UserDefaults.standard
    private var systemAssertionID: IOPMAssertionID = 0
    private var displayAssertionID: IOPMAssertionID = 0
    private var hasSystemAssertion = false
    private var hasDisplayAssertion = false

    private let capsLockReader = SystemCapsLockReader()
    private let capsLockWriter = CapsLockWriteCoordinator()
    private let dedicatedTap = DedicatedCapsLockTap()
    private let hotkeyController = GlobalHotkeyController()
    private let displayDimmer = BuiltInDisplayDimmer()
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
    private var deadline: Date?
    private var monitorTimer: Timer?
    private var hotspotTimer: Timer?
    private var userActivityTimer: Timer?
    private var userActivityAssertionID: IOPMAssertionID = 0
    private var hotspotProbeInFlight = false

    private var lastCapsLockState = false
    private var suppressCapsLockEventsUntil: TimeInterval = 0
    private var recentExplicitUserActionUntil: TimeInterval = 0
    private var suppressInputSourceRecoveryUntil: TimeInterval = 0
    private var pendingCapsLockOffWorkItem: DispatchWorkItem?
    private var pendingInputSourceRecoveryWorkItem: DispatchWorkItem?
    private var secureInputOverrideActive = false
    private var secureInputWriteInFlight = false

    private var lastObservedLidClosed: Bool? = nil
    private var didRequestDisplaySleepForClosedLid = false
    private var monitoringStarted = false

    init() {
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
        self.idleDimTargetBrightness = min(max(savedDimBrightness, 0), 1)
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
        self.lastCapsLockState = capsLockReader.currentState() ?? Self.readFallbackCapsLock()
        let initialLid = Self.readClamshellClosed()
        self.isLidClosed = initialLid ?? false
        self.lastObservedLidClosed = initialLid
    }

    /// Must be called after NSApplication has started (never synchronously inside App.init).
    func startMonitoring() {
        guard !monitoringStarted else { return }
        monitoringStarted = true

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
            await self?.refreshHelperStatus(recoverStaleDisableSleep: true)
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
        if !helperError.isEmpty {
            return .error
        }
        return isActive ? .active : .off
    }

    var statusBadgeTitle: String {
        if !isActive {
            return L10n.t("已关闭", "Off")
        }
        var parts: [String] = []
        if closedLidEnabled && helperAuthorized && systemSleepDisabled {
            parts.append(L10n.t("合盖不休眠", "Closed-Lid"))
        } else {
            parts.append(L10n.t("防空闲休眠", "Idle Awake"))
        }
        if keepScreenAwakeEnabled {
            parts.append(L10n.t("不熄屏·不锁屏", "No Dim / Lock"))
        }
        return parts.joined(separator: " · ")
    }

    var formattedCountdown: String {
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

    func setActive(_ active: Bool, source: ToggleSource = .ui) {
        guard active != isActive else { return }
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

        isActive = active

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
            let shouldSleepAfterTimer = (source == .timer && Self.readClamshellClosed() == true)
            releaseIOPMAssertions()
            syncUserActivityTimer()
            clearClosedLidDisableSleep(requestSystemSleepAfter: shouldSleepAfterTimer)
            stopCountdownTimer()
            remainingSeconds = configuredDurationSeconds
            dedicatedTap.stop()
            secureFocusWatcher.stop()
            uppercaseTapActive = false
            syncHotspotTimer()
        }
    }

    private func syncShortcutActivation() {
        if isCustomHotkeyTriggerActive, let binding = customHotkey {
            _ = hotkeyController.register(binding)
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

    func startRecordingHotkey() {
        stopRecordingHotkey()
        hotkeyError = ""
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
                if self.hotkeyController.register(binding) {
                    self.customHotkey = binding
                    self.hotkeyError = ""
                } else {
                    self.hotkeyError = L10n.t("该快捷键已被系统或其他应用占用，请换一个组合。", "Shortcut is already in use by another app.")
                }
                return nil
            }
            return nil
        }
    }

    func stopRecordingHotkey(resumeExisting: Bool = true) {
        let wasRecording = isRecordingHotkey
        isRecordingHotkey = false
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
        customHotkey = nil
        hotkeyController.unregister()
    }

    // MARK: - Accessibility Permission & Uppercase Tap

    func requestAccessibilityPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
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

    private func syncIOPMAssertions() {
        guard isActive else {
            releaseIOPMAssertions()
            return
        }
        if !hasSystemAssertion {
            var id: IOPMAssertionID = 0
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Skylight Awake (Prevent System Idle Sleep)" as CFString,
                &id
            )
            if result == kIOReturnSuccess {
                systemAssertionID = id
                hasSystemAssertion = true
            }
        }

        if keepScreenAwakeEnabled {
            if !hasDisplayAssertion {
                var id: IOPMAssertionID = 0
                let result = IOPMAssertionCreateWithName(
                    kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                    IOPMAssertionLevel(kIOPMAssertionLevelOn),
                    "Skylight Awake (Prevent Display Sleep & Screen Lock)" as CFString,
                    &id
                )
                if result == kIOReturnSuccess {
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
        userActivityTimer?.invalidate()
        userActivityTimer = nil
        guard isActive && keepScreenAwakeEnabled else { return }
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

    private func declareUserActivityPulse() {
        // Resets macOS idle screensaver & automatic lock timers without moving the cursor.
        var id = userActivityAssertionID
        let status = IOPMAssertionDeclareUserActivity(
            "Skylight Awake (Prevent Screen Lock)" as CFString,
            kIOPMUserActiveLocal,
            &id
        )
        if status == kIOReturnSuccess {
            userActivityAssertionID = id
        }
    }

    private func releaseIOPMAssertions() {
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

    private func syncDisplayDimmingAndClosedLid() {
        guard isActive else {
            if displayDimmer.isDimmed {
                displayDimmer.restore()
            }
            if isIdleDimmed { isIdleDimmed = false }
            didRequestDisplaySleepForClosedLid = false
            return
        }

        let lidClosed = (Self.readClamshellClosed() == true)
        if keepScreenAwakeEnabled {
            didRequestDisplaySleepForClosedLid = false
            if lidClosed && hasDisplayAssertion {
                // Priority 1: Closed-lid thermal/panel protection immediately dims built-in backlight to 0.
                displayDimmer.dim(to: 0.0, animated: false)
                if isIdleDimmed { isIdleDimmed = false }
            } else if idleDimBuiltInEnabled && !lidClosed {
                // Priority 2: Smooth perceptual nonlinear idle dimming (external monitors stay fully lit & unlocked).
                let idle = Self.readUserIdleSeconds()
                if idle >= TimeInterval(idleDimTimeoutSeconds) {
                    if displayDimmer.dim(to: Float(idleDimTargetBrightness), animated: true) {
                        if !isIdleDimmed { isIdleDimmed = true }
                    }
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
            // When closed with no external display and screen-awake OFF, explicitly sleep display backlight.
            guard !didRequestDisplaySleepForClosedLid,
                  closedLidEnabled,
                  helperAuthorized,
                  helperSupportsDisplaySleep,
                  Self.hasExternalDisplayConnected() == false else {
                return
            }
            didRequestDisplaySleepForClosedLid = true
            let helper = Self.installedHelperPath
            Task.detached(priority: .utility) {
                let res = AwakeCommandRunner.run("/usr/bin/sudo", ["-n", helper, "display-sleep"], timeout: 6)
                if res.status != 0 {
                    await MainActor.run { [weak self] in
                        self?.didRequestDisplaySleepForClosedLid = false
                    }
                }
            }
        }
    }

    // MARK: - Privileged Closed-Lid Helper

    func refreshHelperStatus(recoverStaleDisableSleep: Bool = false) async {
        let installedPath = Self.installedHelperPath
        let result = await Task.detached(priority: .utility) { () -> (Bool, Bool, Bool) in
            let exists = FileManager.default.isExecutableFile(atPath: installedPath)
            var authorized = false
            var supportsDisplaySleep = false
            if exists {
                let checkOn = AwakeCommandRunner.run("/usr/bin/sudo", ["-n", "-l", installedPath, "on"], timeout: 4)
                authorized = (checkOn.status == 0)
                if authorized {
                    let checkDisp = AwakeCommandRunner.run("/usr/bin/sudo", ["-n", "-l", installedPath, "display-sleep"], timeout: 4)
                    supportsDisplaySleep = (checkDisp.status == 0)
                }
            }
            let pm = AwakeCommandRunner.run("/usr/bin/pmset", ["-g"], timeout: 5)
            let disabled = Self.parseSleepDisabled(pm.stdout)
            return (authorized, supportsDisplaySleep, disabled)
        }.value

        helperAuthorized = result.0
        helperSupportsDisplaySleep = result.1
        systemSleepDisabled = result.2

        if recoverStaleDisableSleep && !isActive && result.2 && result.0 {
            clearClosedLidDisableSleep(requestSystemSleepAfter: false)
        }
    }

    func installClosedLidHelper() {
        guard !helperBusy else { return }
        guard let bundledURL = Bundle.main.url(forResource: "skylight-pmset", withExtension: nil),
              FileManager.default.isExecutableFile(atPath: bundledURL.path) else {
            helperError = L10n.t("未找到内置的 skylight-pmset 辅助工具，请重新构建应用。", "Bundled skylight-pmset helper not found.")
            return
        }

        let user = NSUserName()
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard !user.isEmpty, user.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            helperError = L10n.t("无法识别当前系统用户名。", "Invalid macOS username.")
            return
        }

        helperBusy = true
        helperError = ""

        let srcPath = Self.shellQuoted(bundledURL.path)
        let dstPath = Self.shellQuoted(Self.installedHelperPath)
        let sudoersDst = Self.shellQuoted(Self.sudoersPath)
        let sudoersLine = "\(user) ALL=(root) NOPASSWD: \(Self.installedHelperPath) on, \(Self.installedHelperPath) off, \(Self.installedHelperPath) display-sleep"

        let scriptBody = """
        set -e
        /bin/mkdir -p /usr/local/libexec
        /bin/cp -f \(srcPath) \(dstPath)
        /usr/sbin/chown root:wheel \(dstPath)
        /bin/chmod 755 \(dstPath)
        TMP_SUDOERS=$(/usr/bin/mktemp /tmp/skylight-sudoers.XXXXXX)
        /bin/cat <<'EOF' > "$TMP_SUDOERS"
        # Skylight v2.0 scoped pmset helper rule
        \(sudoersLine)
        EOF
        /bin/chmod 440 "$TMP_SUDOERS"
        /usr/sbin/visudo -cf "$TMP_SUDOERS" >/dev/null
        /usr/sbin/chown root:wheel "$TMP_SUDOERS"
        /bin/mv -f "$TMP_SUDOERS" \(sudoersDst)
        /bin/chmod 440 \(sudoersDst)
        """

        Task.detached(priority: .userInitiated) {
            let outcome = Self.runAdminShellScript(scriptBody)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.helperBusy = false
                if let errorMessage = outcome,
                   !errorMessage.contains("-128") && !errorMessage.localizedCaseInsensitiveContains("cancel") {
                    self.helperError = errorMessage
                } else {
                    self.helperError = ""
                }
            }
            await self.refreshHelperStatus()
            await MainActor.run { [weak self] in
                guard let self else { return }
                if self.isActive && self.closedLidEnabled && self.helperAuthorized {
                    self.applyClosedLidPolicy()
                    self.syncDisplayDimmingAndClosedLid()
                }
            }
        }
    }

    func uninstallClosedLidHelper() {
        guard !helperBusy else { return }
        helperBusy = true
        helperError = ""

        let dstPath = Self.shellQuoted(Self.installedHelperPath)
        let sudoersDst = Self.shellQuoted(Self.sudoersPath)
        let scriptBody = """
        set -e
        /usr/bin/pmset -a disablesleep 0 || true
        /bin/rm -f \(sudoersDst) \(dstPath)
        """

        Task.detached(priority: .userInitiated) {
            let outcome = Self.runAdminShellScript(scriptBody)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.helperBusy = false
                if let errorMessage = outcome,
                   !errorMessage.contains("-128") && !errorMessage.localizedCaseInsensitiveContains("cancel") {
                    self.helperError = errorMessage
                }
            }
            await self.refreshHelperStatus()
        }
    }

    private func applyClosedLidPolicy() {
        guard isActive else { return }
        if !closedLidEnabled {
            clearClosedLidDisableSleep(requestSystemSleepAfter: false)
            return
        }
        guard helperAuthorized else { return }
        let helper = Self.installedHelperPath
        Task.detached(priority: .userInitiated) {
            let res = AwakeCommandRunner.run("/usr/bin/sudo", ["-n", helper, "on"], timeout: 8)
            let pm = AwakeCommandRunner.run("/usr/bin/pmset", ["-g"], timeout: 5)
            let disabled = Self.parseSleepDisabled(pm.stdout)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.systemSleepDisabled = disabled
                if res.status != 0 || !disabled {
                    self.helperError = L10n.t("合盖防睡眠启用失败，请重新授权。", "Failed to enable closed-lid sleep override.")
                } else {
                    self.helperError = ""
                    self.syncDisplayDimmingAndClosedLid()
                }
            }
        }
    }

    private func clearClosedLidDisableSleep(requestSystemSleepAfter: Bool) {
        let shouldRunHelper = helperAuthorized || systemSleepDisabled
        let helper = Self.installedHelperPath
        Task.detached(priority: .userInitiated) {
            if shouldRunHelper && FileManager.default.isExecutableFile(atPath: helper) {
                _ = AwakeCommandRunner.run("/usr/bin/sudo", ["-n", helper, "off"], timeout: 8)
            }
            let pm = AwakeCommandRunner.run("/usr/bin/pmset", ["-g"], timeout: 5)
            let disabled = Self.parseSleepDisabled(pm.stdout)
            await MainActor.run { [weak self] in
                self?.systemSleepDisabled = disabled
            }
            // When an auto-off timer expires with the lid closed, macOS will not
            // immediately sleep from `disablesleep 0` alone; explicitly request sleep.
            if requestSystemSleepAfter && !disabled {
                _ = AwakeCommandRunner.run("/usr/bin/pmset", ["sleepnow"], timeout: 5)
            }
        }
    }

    nonisolated private static func parseSleepDisabled(_ output: String) -> Bool {
        for rawLine in output.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("SleepDisabled") {
                let parts = line.split(whereSeparator: { $0.isWhitespace })
                if parts.count >= 2, parts[1] == "1" {
                    return true
                }
            }
        }
        return false
    }

    nonisolated private static func shellQuoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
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
        return msg.isEmpty ? "Authorization failed (exit \(res.status))." : msg
    }

    // MARK: - Countdown Timer

    private func rescheduleTimer() {
        stopCountdownTimer()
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

    private func setupMonitors() {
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

        // 250ms hardware poll matching Capsomnia's responsive lid-open lock & secure-input checks.
        let monitor = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pollHardwareState()
            }
        }
        monitor.tolerance = 0.05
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
        let lidState = Self.readClamshellClosed()
        let nowClosed = lidState ?? false
        if nowClosed != isLidClosed {
            isLidClosed = nowClosed
        }
        // Continuously evaluate closed-lid & idle built-in dimming every 250ms while active.
        if isActive {
            syncDisplayDimmingAndClosedLid()
        }

        // Lid-open lock: trigger only on a verified closed -> open transition while unlocked.
        if let lidState {
            let didOpenFromClosed = (lastObservedLidClosed == true && lidState == false)
            lastObservedLidClosed = lidState
            if didOpenFromClosed && isActive && keepScreenAwakeEnabled && lockOnLidOpen {
                if Self.isScreenLocked() == false {
                    Self.lockScreenImmediately()
                }
            }
        } else {
            lastObservedLidClosed = nil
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

    // MARK: - Zero-Subprocess Hotspot Keep-Alive

    private func syncHotspotTimer() {
        hotspotTimer?.invalidate()
        hotspotTimer = nil
        guard isActive && keepHotspotEnabled else {
            hotspotGateway = nil
            return
        }
        probeHotspotGateway()
        let timer = Timer(timeInterval: 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.probeHotspotGateway()
            }
        }
        timer.tolerance = 10.0
        RunLoop.main.add(timer, forMode: .common)
        hotspotTimer = timer
    }

    private func probeHotspotGateway() {
        guard !hotspotProbeInFlight else { return }
        guard let gateway = HotspotRouteInspector.currentHotspotGateway() else {
            hotspotGateway = nil
            return
        }
        hotspotGateway = gateway
        hotspotProbeInFlight = true
        Task.detached(priority: .utility) {
            _ = AwakeCommandRunner.run("/sbin/ping", ["-n", "-c", "1", "-W", "1000", gateway], timeout: 5)
            await MainActor.run { [weak self] in
                self?.hotspotProbeInFlight = false
            }
        }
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
            src.setEventHandler { [weak self] in
                MainActor.assumeIsolated {
                    self?.cleanupSynchronouslyOnExit()
                }
                exit(0)
            }
            src.resume()
            signalSources.append(src)
        }
    }

    private func cleanupSynchronouslyOnExit() {
        stopCountdownTimer()
        cancelPendingCapsLockOff()
        cancelPendingInputSourceRecovery()
        hotspotTimer?.invalidate()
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
        if (helperAuthorized || systemSleepDisabled) && FileManager.default.isExecutableFile(atPath: Self.installedHelperPath) {
            _ = AwakeCommandRunner.run("/usr/bin/sudo", ["-n", Self.installedHelperPath, "off"], timeout: 6)
        }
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
        if let locked = session["CGSSessionScreenIsLocked"] as? NSNumber {
            return locked.boolValue
        }
        guard (session[kCGSessionOnConsoleKey as String] as? NSNumber)?.boolValue == true else {
            return nil
        }
        return false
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
