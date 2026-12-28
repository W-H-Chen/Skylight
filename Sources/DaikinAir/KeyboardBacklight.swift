import Foundation
import Darwin
import ObjectiveC
import Combine

struct KeyboardSample: Equatable, Sendable {
    let id: UInt64
    let brightness: Float
    let level: Float

    var valid: Bool { id != 0 && (0...1).contains(brightness) && (0...1).contains(level) }
    var isDark: Bool { brightness <= 0.00001 && level <= 0.00001 }
}

/// The only selectors used here are for the *built-in* illumination, not Caps Lock,
/// automatic brightness, or keyboard idle time. Reject unknown method signatures.
final class KeyboardDriver {
    private typealias IDs = @convention(c) (AnyObject, Selector) -> Unmanaged<AnyObject>?
    private typealias IsBuiltIn = @convention(c) (AnyObject, Selector, UInt64) -> ObjCBool
    private typealias Get = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias SetLight = @convention(c) (AnyObject, Selector, Float, Int32, ObjCBool, UInt64) -> ObjCBool

    private let client: NSObject
    private let ids: IDs
    private let builtIn: IsBuiltIn
    private let brightness: Get
    private let level: Get
    private let set: SetLight
    private static let framework = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness",
                                          RTLD_LAZY | RTLD_LOCAL) != nil

    convenience init?() {
        guard Self.framework, let type = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return nil }
        self.init(type: type)
    }

    #if SKYLIGHT_TEST
    private var simulated = false
    convenience init?(simulated type: NSObject.Type) {
        guard type !== NSClassFromString("KeyboardBrightnessClient") else { return nil }
        self.init(type: type)
        simulated = true
    }
    #endif

    private init?(type: NSObject.Type) {
        func implementation(_ name: String, _ signature: String) -> IMP? {
            guard let method = class_getInstanceMethod(type, NSSelectorFromString(name)),
                  let encoding = method_getTypeEncoding(method) else { return nil }
            let normalized = String(cString: encoding).filter { !$0.isNumber }.replacingOccurrences(of: "c", with: "B")
            return normalized == signature ? method_getImplementation(method) : nil
        }
        guard let ids = implementation("copyKeyboardBacklightIDs", "@@:"),
              let builtIn = implementation("isKeyboardBuiltIn:", "B@:Q"),
              let brightness = implementation("brightnessForKeyboard:", "f@:Q"),
              let level = implementation("backlightLevelForKeyboard:", "f@:Q"),
              let set = implementation("setBrightness:fadeSpeed:commit:forKeyboard:", "B@:fiBQ") else { return nil }
        self.ids = unsafeBitCast(ids, to: IDs.self)
        self.builtIn = unsafeBitCast(builtIn, to: IsBuiltIn.self)
        self.brightness = unsafeBitCast(brightness, to: Get.self)
        self.level = unsafeBitCast(level, to: Get.self)
        self.set = unsafeBitCast(set, to: SetLight.self)
        client = type.init()
    }

    func read() -> KeyboardSample? {
        guard let values = ids(client, NSSelectorFromString("copyKeyboardBacklightIDs"))?.takeRetainedValue() as? [NSNumber],
              let id = values.map(\.uint64Value).first(where: {
                  $0 > 0 && builtIn(client, NSSelectorFromString("isKeyboardBuiltIn:"), $0).boolValue
              }) else { return nil }
        let sample = KeyboardSample(id: id,
            brightness: brightness(client, NSSelectorFromString("brightnessForKeyboard:"), id),
            level: level(client, NSSelectorFromString("backlightLevelForKeyboard:"), id))
        return sample.valid ? sample : nil
    }

    func write(id: UInt64, brightness: Float) -> Bool {
        #if SKYLIGHT_TEST
        guard simulated else { return false }
        #endif
        guard id != 0, (0...1).contains(brightness),
              builtIn(client, NSSelectorFromString("isKeyboardBuiltIn:"), id).boolValue else { return false }
        // Do not commit a new user preference for ambient-light adjustment.
        return set(client, NSSelectorFromString("setBrightness:fadeSpeed:commit:forKeyboard:"),
                   brightness, 0, false, id).boolValue
    }
}

enum KeyboardLightState: Equatable, Sendable {
    case normal, checking, dark, unavailable, unconfirmed, restoring, restoreFailed
}

/// Access only on KeyboardBacklight's serial worker. Keep the exact Float, even when
/// the reported brightness is tiny but the hardware's backlight level is nonzero.
final class KeyboardLightSession: @unchecked Sendable {
    private let defaults: UserDefaults
    private static let key = "awakeKeyboardRestore37"
    private var awaitingDark = false
    #if SKYLIGHT_TEST
    var readOverride: (() -> KeyboardSample?)?
    var writeOverride: ((UInt64, Float) -> Bool)?
    #else
    private var driver: KeyboardDriver?
    #endif

    init(defaults: UserDefaults) { self.defaults = defaults }

    private func read() -> KeyboardSample? {
        #if SKYLIGHT_TEST
        return readOverride?()
        #else
        if driver == nil { driver = KeyboardDriver() }
        guard let sample = driver?.read() else {
            driver = nil
            return nil
        }
        return sample
        #endif
    }

    private func write(_ id: UInt64, _ value: Float) -> Bool {
        #if SKYLIGHT_TEST
        return writeOverride?(id, value) == true
        #else
        return driver?.write(id: id, brightness: value) == true
        #endif
    }

    private var saved: (id: UInt64, value: Float)? {
        guard let record = defaults.dictionary(forKey: Self.key),
              let id = record["id"] as? NSNumber, id.uint64Value != 0,
              let value = (record["value"] as? NSNumber)?.floatValue,
              value > 0, value <= 1 else { return nil }
        return (id.uint64Value, value)
    }

    func darken() -> KeyboardLightState {
        guard let current = read(), current.valid else { return .unavailable }
        if let saved, saved.id != current.id {
            // Never apply an old keyboard's setting to a newly enumerated device.
            clear()
        }
        if current.isDark { return .dark }
        guard current.brightness > 0 else { return .unconfirmed }
        defaults.set(["id": NSNumber(value: current.id), "value": NSNumber(value: current.brightness)], forKey: Self.key)
        guard write(current.id, 0) else {
            clear()
            return .unconfirmed
        }
        awaitingDark = true
        return .checking
    }

    private func clear() {
        awaitingDark = false
        defaults.removeObject(forKey: Self.key)
    }

    func verify() -> KeyboardLightState {
        awaitingDark = false
        guard let sample = read(), sample.valid, sample.id == saved?.id else { return .unconfirmed }
        return sample.isDark ? .dark : .unconfirmed
    }

    func restore() -> KeyboardLightState {
        guard let saved else { return .normal }
        guard let current = read(), current.valid else { return .restoreFailed }
        // A rapid wake can arrive before the zero write is visible. Queue the saved
        // level last in that case, but never overwrite a different manual level.
        let pending = awaitingDark && current.brightness == saved.value
        if current.id == saved.id && (current.brightness <= 0.00001 || pending) {
            guard write(saved.id, saved.value) else { return .restoreFailed }
            awaitingDark = false
            guard verifyRestore() == .normal else { return .restoring }
        } else {
            clear()
        }
        return .normal
    }

    func verifyRestore() -> KeyboardLightState {
        guard let saved else { return .normal }
        guard let current = read(), current.valid,
              current.id != saved.id || current.brightness > 0.00001 else { return .restoreFailed }
        clear()
        return .normal
    }
}

@MainActor
final class KeyboardBacklight: ObservableObject {
    @Published private(set) var state: KeyboardLightState = .normal
    private(set) var lastCheck: (date: Date, confirmed: Bool)?
    private let queue = DispatchQueue(label: "local.skylight.keyboard-light", qos: .userInitiated)
    private let session: KeyboardLightSession
    private var dark = false
    private var revision = 0
    private var verifyTask: Task<Void, Never>?

    init(defaults: UserDefaults) { session = KeyboardLightSession(defaults: defaults) }
    #if SKYLIGHT_TEST
    init(testSession: KeyboardLightSession) { session = testSession }
    #endif

    func sync(dark requested: Bool, retry: Bool = false) {
        guard requested != dark || retry else { return }
        dark = requested
        revision += 1
        verifyTask?.cancel()
        let token = revision
        let session = self.session
        queue.async { [weak self] in
            let next = requested ? session.darken() : session.restore()
            DispatchQueue.main.async { [weak self] in self?.finish(next, token: token) }
        }
    }

    private func finish(_ next: KeyboardLightState, token: Int) {
        guard token == revision else { return }
        if [.dark, .unconfirmed, .unavailable].contains(next) {
            lastCheck = (Date(), next == .dark)
        }
        if state != next { state = next }
        guard next == .checking || next == .restoring else { return }
        verifyTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
            guard let self, token == self.revision else { return }
            let session = self.session
            self.queue.async { [weak self] in
                let result = next == .checking ? session.verify() : session.verifyRestore()
                DispatchQueue.main.async { [weak self] in self?.finish(result, token: token) }
            }
        }
    }

    #if SKYLIGHT_TEST
    func preview(_ next: KeyboardLightState, last: Date? = nil) {
        lastCheck = last.map { ($0, true) }
        state = next
    }
    #endif

    func retry() { sync(dark: dark, retry: true) }

    func shutdown() {
        revision += 1
        verifyTask?.cancel()
        let done = DispatchSemaphore(value: 0)
        let session = self.session
        queue.async {
            _ = session.restore()
            done.signal()
        }
        _ = done.wait(timeout: .now() + .milliseconds(450))
    }
}
