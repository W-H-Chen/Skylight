import AppKit
import Darwin
import Foundation
import SystemConfiguration

@_silgen_name("proc_pidpath")
private func skylight_proc_pidpath(_ pid: Int32, _ buffer: UnsafeMutableRawPointer, _ bufferSize: UInt32) -> Int32

// MARK: - Route 3 Decoupled Protocols & Control Capabilities

struct TrafficControlCapabilities: OptionSet, Sendable {
    let rawValue: Int

    static let quotaAlerts          = TrafficControlCapabilities(rawValue: 1 << 0)
    static let abnormalUploadAlerts = TrafficControlCapabilities(rawValue: 1 << 1)
    static let perAppBlock          = TrafficControlCapabilities(rawValue: 1 << 2)
    static let perAppThrottle       = TrafficControlCapabilities(rawValue: 1 << 3)
    static let perDomainBlock       = TrafficControlCapabilities(rawValue: 1 << 4)
    static let autoEnforceOnQuota   = TrafficControlCapabilities(rawValue: 1 << 5)

    var supportsPacketControl: Bool {
        contains(.perAppBlock) || contains(.perAppThrottle) || contains(.perDomainBlock)
    }
}

enum TrafficRuleKind: String, Codable, CaseIterable, Identifiable {
    case quotaAlert     // Active now (zero-privilege)
    case blockApp       // Reserved for Network Extension plugin
    case throttleApp    // Reserved for Network Extension plugin
    case blockDomain    // Reserved for Network Extension plugin

    var id: Self { self }

    var title: String {
        switch self {
        case .quotaAlert: return L10n.t("设配额提醒", "Quota Alert")
        case .blockApp: return L10n.t("断网", "Block Network")
        case .throttleApp: return L10n.t("限速", "Throttle Speed")
        case .blockDomain: return L10n.t("屏蔽网站", "Block Website")
        }
    }

    var requiresSystemExtension: Bool {
        self != .quotaAlert
    }
}

enum TrafficQuotaPeriod: String, Codable, CaseIterable, Identifiable {
    case daily
    case weekly
    case monthly

    var id: Self { self }

    var title: String {
        switch self {
        case .daily: return L10n.t("每日", "Daily")
        case .weekly: return L10n.t("每周", "Weekly")
        case .monthly: return L10n.t("每月", "Monthly")
        }
    }
}

struct TrafficRule: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var appID: String
    var appName: String
    var bundlePath: String
    var kind: TrafficRuleKind
    var period: TrafficQuotaPeriod = .daily
    var limitGB: Double = 2.0
    var throttleDownKBps: Int = 512
    var throttleUpKBps: Int = 256
    var domain: String = ""
    var enabled: Bool = true
    var createdAt: Date = Date()
}

enum TrafficControlStatus: Equatable {
    case monitorAndAlertReady
    case fullControlActive
    case extensionRequired
}

enum TrafficControlResult: Equatable {
    case applied
    case requiresSystemExtension
    case failed(String)
}

protocol TrafficControlEngine: AnyObject {
    var engineTitle: String { get }
    var capabilities: TrafficControlCapabilities { get }
    var status: TrafficControlStatus { get }
    func applyRule(_ rule: TrafficRule) -> TrafficControlResult
    func removeRule(id: UUID)
}

/// Default Route 3 zero-privilege implementation: handles quota & abnormal upload alerts out of the box,
/// and cleanly reports `.requiresSystemExtension` for kernel-level packet rules until a signed
/// Network Extension (`NEFilterDataProvider` / `NETransparentProxyProvider`) plugin is installed.
final class UserSpaceTrafficControlEngine: TrafficControlEngine {
    var engineTitle: String {
        L10n.t("纯用户态监控引擎（零权限）", "User-Space Monitor Engine (Zero-Privilege)")
    }

    var capabilities: TrafficControlCapabilities {
        [.quotaAlerts, .abnormalUploadAlerts]
    }

    var status: TrafficControlStatus {
        .monitorAndAlertReady
    }

    func applyRule(_ rule: TrafficRule) -> TrafficControlResult {
        if rule.kind == .quotaAlert {
            return .applied
        }
        return .requiresSystemExtension
    }

    func removeRule(id: UUID) {
        // No kernel state to tear down in user-space mode.
    }
}

// MARK: - Sample Frame Models

struct LiveProcessSample: Identifiable, Hashable {
    let pid: Int32
    let processName: String
    let appID: String
    let appName: String
    let bundlePath: String
    let rxBps: Double
    let txBps: Double
    let lanRxBps: Double
    let lanTxBps: Double
    let isProxy: Bool
    let usesProxy: Bool
    let isLocalOnly: Bool

    var id: String { "\(appID)#\(pid)" }
    var totalInternetBps: Double { isProxy ? 0 : (rxBps + txBps) }
    var displayRxBps: Double { isLocalOnly ? lanRxBps : (rxBps > 0 ? rxBps : lanRxBps) }
    var displayTxBps: Double { isLocalOnly ? lanTxBps : (txBps > 0 ? txBps : lanTxBps) }
    var sortScore: Double { displayRxBps + displayTxBps }
}

struct TrafficSampleFrame {
    let timestamp: Date
    let elapsedSeconds: Double
    let network: TrafficNetworkInfo
    let internetRxBytes: Int64
    let internetTxBytes: Int64
    let lanRxBytes: Int64
    let lanTxBytes: Int64
    let appDeltas: [TrafficBucketDelta]
    let hostDeltas: [TrafficHostDelta]
    let activeProcesses: [LiveProcessSample]
}

protocol TrafficCollectorEngine: AnyObject {
    var engineName: String { get }
    var onSample: ((TrafficSampleFrame) -> Void)? { get set }
    func start()
    func stop()
}

// MARK: - App Icon Cache

@MainActor
final class TrafficIconCache {
    static let shared = TrafficIconCache()
    private var cache: [String: NSImage] = [:]
    private var missing = Set<String>()

    func icon(for bundlePath: String, appID: String) -> NSImage? {
        let key = bundlePath.isEmpty ? appID : bundlePath
        if let existing = cache[key] {
            return existing
        }
        if missing.contains(key) {
            return nil
        }
        guard !bundlePath.isEmpty, FileManager.default.fileExists(atPath: bundlePath) else {
            if missing.count >= 512 { missing.removeAll(keepingCapacity: true) }
            missing.insert(key)
            return nil
        }
        let img = NSWorkspace.shared.icon(forFile: bundlePath)
        img.size = NSSize(width: 32, height: 32)
        if cache.count >= 256 { cache.removeAll(keepingCapacity: true) }
        cache[key] = img
        return img
    }
}

// MARK: - Async Reverse DNS & Domain Grouping

private final class ReverseDNSCache: @unchecked Sendable {
    private let lock = NSLock()
    private var cache: [String: String] = [:]
    private var insertionOrder: [String] = []
    private var pending = Set<String>()
    private let resolveQueue = DispatchQueue(label: "local.skylight.traffic.rdns", qos: .background, attributes: .concurrent)

    func hostAndDomain(for ip: String) -> (host: String, domain: String) {
        lock.lock()
        let cached = cache[ip]
        let alreadyPending = pending.contains(ip)
        if cached == nil && !alreadyPending && pending.count < 12 {
            pending.insert(ip)
            lock.unlock()
            resolveAsync(ip: ip)
            return (ip, Self.knownServiceOrIP(ip))
        }
        lock.unlock()

        if let resolved = cached, !resolved.isEmpty {
            return (resolved, Self.extractRootDomain(from: resolved))
        }
        return (ip, Self.knownServiceOrIP(ip))
    }

    private func resolveAsync(ip: String) {
        resolveQueue.async { [weak self] in
            let resolved = Self.reverseLookup(ip: ip) ?? ""
            guard let self else { return }
            self.lock.lock()
            self.pending.remove(ip)
            if self.cache[ip] == nil {
                if self.cache.count >= 2048 {
                    let evictCount = min(512, self.insertionOrder.count)
                    for old in self.insertionOrder.prefix(evictCount) {
                        self.cache.removeValue(forKey: old)
                    }
                    self.insertionOrder.removeFirst(evictCount)
                }
                self.insertionOrder.append(ip)
            }
            self.cache[ip] = resolved
            self.lock.unlock()
        }
    }

    private static func reverseLookup(ip: String) -> String? {
        var hints = addrinfo()
        hints.ai_flags = AI_NUMERICHOST
        var res: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(ip, nil, &hints, &res) == 0, let info = res else { return nil }
        defer { freeaddrinfo(res) }
        var hostBuf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let status = getnameinfo(info.pointee.ai_addr, info.pointee.ai_addrlen,
                                 &hostBuf, socklen_t(hostBuf.count),
                                 nil, 0, NI_NAMEREQD)
        guard status == 0 else { return nil }
        let name = String(cString: hostBuf).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return name.isEmpty ? nil : name
    }

    private static let multiPartTLDs: Set<String> = [
        "com.cn", "net.cn", "org.cn", "gov.cn", "edu.cn",
        "co.uk", "org.uk", "co.jp", "ne.jp", "com.hk", "com.tw", "com.au", "com.sg"
    ]

    static func extractRootDomain(from host: String) -> String {
        let lower = host.lowercased()
        let parts = lower.split(separator: ".").map(String.init)
        guard parts.count >= 2 else { return lower }
        if parts.count >= 3 {
            let tail2 = "\(parts[parts.count - 2]).\(parts[parts.count - 1])"
            if multiPartTLDs.contains(tail2) {
                return "\(parts[parts.count - 3]).\(tail2)"
            }
        }
        return "\(parts[parts.count - 2]).\(parts[parts.count - 1])"
    }

    private static func knownServiceOrIP(_ ip: String) -> String {
        if ip.hasPrefix("17.") { return "apple.com" }
        if ip.hasPrefix("104.16.") || ip.hasPrefix("104.17.") || ip.hasPrefix("104.18.") || ip.hasPrefix("172.64.") || ip.hasPrefix("172.67.") || ip.hasPrefix("162.159.") {
            return "cloudflare.com"
        }
        if ip.hasPrefix("142.250.") || ip.hasPrefix("142.251.") || ip.hasPrefix("172.217.") || ip.hasPrefix("216.58.") {
            return "google.com"
        }
        if ip.hasPrefix("140.82.") || ip.hasPrefix("185.199.") {
            return "github.com"
        }
        if ip.hasPrefix("120.232.") || ip.hasPrefix("120.233.") || ip.hasPrefix("183.236.") || ip.hasPrefix("101.91.") {
            return "qq.com / wechat"
        }
        return ip
    }
}

// MARK: - User-Space Nettop Streaming Collector (Zero-Privilege, Zero-SIP)

final class UserSpaceTrafficCollector: TrafficCollectorEngine, @unchecked Sendable {
    var engineName: String {
        L10n.t("nettop 流式采集器（免 Root）", "nettop Streaming Collector (No Root)")
    }

    var onSample: ((TrafficSampleFrame) -> Void)?

    private let workQueue = DispatchQueue(label: "local.skylight.traffic.collector", qos: .utility)
    private var process: Process?
    private var pipe: Pipe?
    private var generation = 0
    private var running = false
    private var lineBuffer = Data()
    private var currentFrameLines: [String] = []
    private var hasReceivedBaseline = false
    private var lastFrameDate = Date()

    // Previous cumulative counters
    private struct ProcKey: Hashable {
        let pid: Int32
        let name: String
    }
    private struct CounterPair {
        var rx: Int64
        var tx: Int64
    }
    private var prevProcTotals: [ProcKey: CounterPair] = [:]
    private var prevSocketTotals: [String: CounterPair] = [:]

    // Cached process -> App resolution
    private struct ResolvedApp {
        let appID: String
        let appName: String
        let bundlePath: String
        let isProxy: Bool
        let isLocalDaemon: Bool
    }
    private var pidCache: [ProcKey: ResolvedApp] = [:]
    private var dynamicProxyPorts = Set<UInt16>()
    private var lastProxyRefresh = Date.distantPast
    private var lastNetworkRefresh = Date.distantPast
    private var cachedNetwork = TrafficNetworkInfo(
        id: "default",
        name: "Wi-Fi",
        kind: .wifi,
        interfaceName: "en0",
        gatewayMAC: "",
        lastSeen: Date()
    )
    private let rdns = ReverseDNSCache()

    private static let knownProxyNames: [String] = [
        "mihomo", "clash", "sing-box", "singbox", "surge", "v2ray", "xray",
        "shadowsocks", "ss-local", "sslocal", "maomaoyun", "trojan", "hysteria",
        "stash", "loon", "flclash", "nekoray", "clashx", "verge-mihomo",
        "tailscaled", "wireguard", "openvpn", "atrustxtunnel", "cloudflared",
        "privoxy", "tinyproxy", "shadowrocket", "quantumult", "v2rayu", "v2rayn",
        "clash-verge", "clash-meta", "clashmeta", "tuic", "naive"
    ]
    private static let exactProxyNames: Set<String> = ["dae", "daed"]

    static func matchesProxyName(exec: String, fallback: String, app: String) -> Bool {
        let lowerExec = exec.lowercased()
        let lowerFallback = fallback.lowercased()
        let lowerApp = app.lowercased()
        if exactProxyNames.contains(lowerExec) || exactProxyNames.contains(lowerFallback) || exactProxyNames.contains(lowerApp) {
            return true
        }
        return knownProxyNames.contains { kw in
            lowerExec.contains(kw) || lowerFallback.contains(kw) || lowerApp.contains(kw)
        }
    }

    private static let localOnlyDaemons: Set<String> = [
        "mdnsresponder", "usbmuxd", "ampdevicediscoveryagent", "rapportd",
        "netbiosd", "remoted", "remotepairingd", "sharingd", "airplayxpchelper",
        "airplayuiagent", "airportd", "awdd", "wifivelocityd", "configd"
    ]

    func start() {
        workQueue.async { [weak self] in
            guard let self, !self.running else { return }
            self.running = true
            self.refreshSystemProxyPorts()
            self.refreshActiveNetwork()
            self.launchNettop()
        }
    }

    func stop() {
        workQueue.sync {
            running = false
            teardownNettopLocked()
        }
    }

    deinit {
        if let p = process, p.isRunning {
            p.terminate()
        }
    }

    private func teardownNettopLocked() {
        generation += 1
        process?.terminationHandler = nil
        lineBuffer.removeAll()
        currentFrameLines.removeAll()
        hasReceivedBaseline = false
        prevProcTotals.removeAll()
        prevSocketTotals.removeAll()
        pidCache.removeAll()
        pipe?.fileHandleForReading.readabilityHandler = nil
        if let p = process, p.isRunning {
            p.terminate()
        }
        process = nil
        pipe = nil
    }

    private func launchNettop() {
        guard running else { return }
        teardownNettopLocked()

        let token = generation
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/nettop")
        // Continuous 1-second CSV frames, numeric (no blocking DNS), exact byte counters
        proc.arguments = ["-L", "0", "-s", "1", "-x", "-n", "-J", "bytes_in,bytes_out"]

        let outPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = FileHandle.nullDevice

        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard let self else { return }
            if chunk.isEmpty {
                handle.readabilityHandler = nil
                return
            }
            self.workQueue.async {
                guard self.running, token == self.generation else { return }
                self.consumeChunk(chunk)
            }
        }

        proc.terminationHandler = { [weak self] _ in
            guard let self else { return }
            self.workQueue.asyncAfter(deadline: .now() + 2.0) {
                guard self.running, token == self.generation else { return }
                self.launchNettop()
            }
        }

        do {
            try proc.run()
            self.process = proc
            self.pipe = outPipe
        } catch {
            workQueue.asyncAfter(deadline: .now() + 3.0) { [weak self] in
                guard let self, self.running, self.generation == token else { return }
                self.launchNettop()
            }
        }
    }

    private func consumeChunk(_ data: Data) {
        guard data.count <= 4_194_304 - lineBuffer.count else {
            lineBuffer.removeAll()
            currentFrameLines.removeAll()
            return
        }
        lineBuffer.append(data)
        let newline: UInt8 = 0x0A
        var cursor = lineBuffer.startIndex
        let end = lineBuffer.endIndex
        while cursor < end, let idx = lineBuffer[cursor..<end].firstIndex(of: newline) {
            let lineLen = idx - cursor
            if lineLen > 0 && lineLen <= 8192,
               var line = String(data: lineBuffer[cursor..<idx], encoding: .utf8) {
                if line.hasSuffix("\r") { line.removeLast() }
                if line.hasPrefix(",bytes_in,bytes_out") {
                    if !currentFrameLines.isEmpty {
                        processFrame(currentFrameLines)
                        currentFrameLines.removeAll(keepingCapacity: true)
                    }
                } else if !line.isEmpty && currentFrameLines.count < 65536 {
                    currentFrameLines.append(line)
                }
            }
            cursor = lineBuffer.index(after: idx)
        }
        if cursor > lineBuffer.startIndex {
            lineBuffer.removeSubrange(lineBuffer.startIndex..<cursor)
        }
    }

    // MARK: - Frame Parsing & Attribution

    private struct ParsedSocket {
        let key: String
        let proto: String
        let localHost: String
        let localPort: UInt16
        let remoteHost: String
        let remotePort: UInt16
        let rx: Int64
        let tx: Int64
    }

    private struct ParsedProcess {
        let key: ProcKey
        let rx: Int64
        let tx: Int64
        var sockets: [ParsedSocket]
    }

    private func processFrame(_ lines: [String]) {
        let now = Date()
        if now.timeIntervalSince(lastProxyRefresh) >= 10 {
            refreshSystemProxyPorts()
        }
        if now.timeIntervalSince(lastNetworkRefresh) >= 5 {
            refreshActiveNetwork()
        }

        // 1. Parse process blocks and child sockets
        var parsedProcs: [ParsedProcess] = []
        parsedProcs.reserveCapacity(min(lines.count, 256))
        var activeKeys = Set<ProcKey>()
        activeKeys.reserveCapacity(min(lines.count, 256))
        var currentProcValid = false

        for line in lines {
            if isSocketLine(line) {
                guard currentProcValid, !parsedProcs.isEmpty, let sock = parseSocketLine(line) else { continue }
                parsedProcs[parsedProcs.count - 1].sockets.append(sock)
            } else if let proc = parseProcessHeader(line) {
                parsedProcs.append(proc)
                activeKeys.insert(proc.key)
                currentProcValid = true
            } else {
                currentProcValid = false
            }
        }

        // Prune dead PIDs from cache
        if pidCache.count > activeKeys.count + 32 {
            pidCache = pidCache.filter { activeKeys.contains($0.key) }
        }

        // 2. Discover local proxy listening ports owned by proxy processes
        var frameProxyPorts = dynamicProxyPorts
        var resolvedByKey: [ProcKey: ResolvedApp] = [:]
        for proc in parsedProcs {
            let resolved = resolveApp(key: proc.key)
            resolvedByKey[proc.key] = resolved
            if resolved.isProxy {
                for s in proc.sockets {
                    if isLoopbackHost(s.localHost), s.localPort > 0 {
                        // Listening socket (*:* or loopback client connected to this localPort)
                        if s.remoteHost == "*" || (isLoopbackHost(s.remoteHost) && s.localPort < 49152) {
                            frameProxyPorts.insert(s.localPort)
                        }
                    }
                }
            }
        }

        // Aggregate duplicate socket descriptors per process before diffing
        func aggregateSockets(for proc: ParsedProcess) -> [(sKey: String, sample: ParsedSocket, total: CounterPair)] {
            var order: [String] = []
            var totals: [String: (sample: ParsedSocket, total: CounterPair)] = [:]
            for s in proc.sockets {
                let sKey = "\(proc.key.pid)|\(proc.key.name)|\(s.key)"
                if var existing = totals[sKey] {
                    existing.total.rx &+= s.rx
                    existing.total.tx &+= s.tx
                    totals[sKey] = existing
                } else {
                    order.append(sKey)
                    totals[sKey] = (s, CounterPair(rx: s.rx, tx: s.tx))
                }
            }
            return order.compactMap { k in totals[k].map { (k, $0.sample, $0.total) } }
        }

        // 3. Baseline frame: store counters without emitting startup spikes
        if !hasReceivedBaseline {
            for proc in parsedProcs {
                prevProcTotals[proc.key] = CounterPair(rx: proc.rx, tx: proc.tx)
                for entry in aggregateSockets(for: proc) {
                    prevSocketTotals[entry.sKey] = entry.total
                }
            }
            hasReceivedBaseline = true
            lastFrameDate = now
            return
        }

        let elapsed = max(0.25, min(5.0, now.timeIntervalSince(lastFrameDate)))
        lastFrameDate = now

        // 4. Compute per-process and per-socket deltas
        var nextProcTotals: [ProcKey: CounterPair] = [:]
        var nextSocketTotals: [String: CounterPair] = [:]

        struct AppAgg {
            var appName: String
            var bundlePath: String
            var rx: Int64 = 0
            var tx: Int64 = 0
            var lanRx: Int64 = 0
            var lanTx: Int64 = 0
            var isProxy: Bool
        }
        var appAggs: [String: AppAgg] = [:]
        var hostAggs: [String: TrafficHostDelta] = [:]
        var activeProcs: [LiveProcessSample] = []

        var frameInternetRx: Int64 = 0
        var frameInternetTx: Int64 = 0
        var frameLanRx: Int64 = 0
        var frameLanTx: Int64 = 0

        for proc in parsedProcs {
            nextProcTotals[proc.key] = CounterPair(rx: proc.rx, tx: proc.tx)
            let prevP = prevProcTotals[proc.key]
            // For brand-new processes appearing after baseline, their cumulative bytes occurred in this interval.
            let procDeltaRx = prevP.map { proc.rx >= $0.rx ? (proc.rx - $0.rx) : 0 } ?? max(0, proc.rx)
            let procDeltaTx = prevP.map { proc.tx >= $0.tx ? (proc.tx - $0.tx) : 0 } ?? max(0, proc.tx)

            let resolved = resolvedByKey[proc.key] ?? resolveApp(key: proc.key)

            var sockInternetRx: Int64 = 0
            var sockInternetTx: Int64 = 0
            var sockLanRx: Int64 = 0
            var sockLanTx: Int64 = 0
            var usedProxy = false

            for entry in aggregateSockets(for: proc) {
                let sKey = entry.sKey
                let s = entry.sample
                let aggRx = entry.total.rx
                let aggTx = entry.total.tx
                nextSocketTotals[sKey] = entry.total
                guard aggRx > 0 || aggTx > 0 else { continue }

                let prevS = prevSocketTotals[sKey]
                let dRx: Int64
                let dTx: Int64
                if let prevS {
                    dRx = aggRx >= prevS.rx ? (aggRx - prevS.rx) : 0
                    dTx = aggTx >= prevS.tx ? (aggTx - prevS.tx) : 0
                } else {
                    // Brand-new socket opened since last tick
                    dRx = (procDeltaRx > 0) ? min(aggRx, procDeltaRx) : 0
                    dTx = (procDeltaTx > 0) ? min(aggTx, procDeltaTx) : 0
                }
                guard dRx > 0 || dTx > 0 else { continue }

                if resolved.isProxy {
                    sockInternetRx += dRx
                    sockInternetTx += dTx
                    continue
                }

                let classification = classifySocket(s, proxyPorts: frameProxyPorts, isLocalDaemon: resolved.isLocalDaemon)
                switch classification {
                case .localOrLan:
                    sockLanRx += dRx
                    sockLanTx += dTx
                case .proxyInternet:
                    usedProxy = true
                    sockInternetRx += dRx
                    sockInternetTx += dTx
                    let proxyLabel = "Proxy Tunnel"
                    let hostKey = "\(resolved.appID)|\(proxyLabel)|\(s.remoteHost):\(s.remotePort)"
                    let existing = hostAggs[hostKey]
                    hostAggs[hostKey] = TrafficHostDelta(
                        networkID: cachedNetwork.id,
                        appID: resolved.appID,
                        domain: proxyLabel,
                        host: "\(s.remoteHost):\(s.remotePort)",
                        rxBytes: (existing?.rxBytes ?? 0) + dRx,
                        txBytes: (existing?.txBytes ?? 0) + dTx
                    )
                case .directInternet(let remoteIP):
                    sockInternetRx += dRx
                    sockInternetTx += dTx
                    let resolvedHost: (host: String, domain: String)
                    if remoteIP.hasPrefix("UDP:") {
                        resolvedHost = (remoteIP, "UDP")
                    } else {
                        resolvedHost = rdns.hostAndDomain(for: remoteIP)
                    }
                    let hostKey = "\(resolved.appID)|\(resolvedHost.domain)|\(resolvedHost.host)"
                    let existing = hostAggs[hostKey]
                    hostAggs[hostKey] = TrafficHostDelta(
                        networkID: cachedNetwork.id,
                        appID: resolved.appID,
                        domain: resolvedHost.domain,
                        host: resolvedHost.host,
                        rxBytes: (existing?.rxBytes ?? 0) + dRx,
                        txBytes: (existing?.txBytes ?? 0) + dTx
                    )
                }
            }

            // Reconcile short-lived closed sockets whose delta appears in process total
            let accountedRx = sockInternetRx + sockLanRx
            let accountedTx = sockInternetTx + sockLanTx
            let remRx = max(0, procDeltaRx - accountedRx)
            let remTx = max(0, procDeltaTx - accountedTx)

            var finalInternetRx = sockInternetRx
            var finalInternetTx = sockInternetTx
            var finalLanRx = sockLanRx
            var finalLanTx = sockLanTx

            if remRx > 0 || remTx > 0 {
                if resolved.isLocalDaemon || (sockLanRx + sockLanTx > 0 && sockInternetRx + sockInternetTx == 0) {
                    finalLanRx += remRx
                    finalLanTx += remTx
                } else {
                    finalInternetRx += remRx
                    finalInternetTx += remTx
                }
            }

            // Clamp against process total delta (including idle procDelta == 0) to prevent phantom socket spikes
            if prevP != nil {
                if procDeltaRx == 0 {
                    finalInternetRx = 0
                    finalLanRx = 0
                } else if (finalInternetRx + finalLanRx) > procDeltaRx {
                    let scale = Double(procDeltaRx) / Double(finalInternetRx + finalLanRx)
                    finalInternetRx = Int64(Double(finalInternetRx) * scale)
                    finalLanRx = max(0, procDeltaRx - finalInternetRx)
                }
                if procDeltaTx == 0 {
                    finalInternetTx = 0
                    finalLanTx = 0
                } else if (finalInternetTx + finalLanTx) > procDeltaTx {
                    let scale = Double(procDeltaTx) / Double(finalInternetTx + finalLanTx)
                    finalInternetTx = Int64(Double(finalInternetTx) * scale)
                    finalLanTx = max(0, procDeltaTx - finalInternetTx)
                }
            }

            let totalActivity = finalInternetRx + finalInternetTx + finalLanRx + finalLanTx
            guard totalActivity > 0 else { continue }

            if !resolved.isProxy {
                frameInternetRx += finalInternetRx
                frameInternetTx += finalInternetTx
                frameLanRx += finalLanRx
                frameLanTx += finalLanTx
            }

            var agg = appAggs[resolved.appID] ?? AppAgg(
                appName: resolved.appName,
                bundlePath: resolved.bundlePath,
                isProxy: resolved.isProxy
            )
            agg.rx += finalInternetRx
            agg.tx += finalInternetTx
            agg.lanRx += finalLanRx
            agg.lanTx += finalLanTx
            appAggs[resolved.appID] = agg

            activeProcs.append(LiveProcessSample(
                pid: proc.key.pid,
                processName: proc.key.name,
                appID: resolved.appID,
                appName: resolved.appName,
                bundlePath: resolved.bundlePath,
                rxBps: Double(finalInternetRx) / elapsed,
                txBps: Double(finalInternetTx) / elapsed,
                lanRxBps: Double(finalLanRx) / elapsed,
                lanTxBps: Double(finalLanTx) / elapsed,
                isProxy: resolved.isProxy,
                usesProxy: usedProxy,
                isLocalOnly: (finalInternetRx + finalInternetTx == 0) && (finalLanRx + finalLanTx > 0)
            ))
        }

        prevProcTotals = nextProcTotals
        prevSocketTotals = nextSocketTotals

        let appDeltas = appAggs.map { appID, agg in
            TrafficBucketDelta(
                networkID: cachedNetwork.id,
                appID: appID,
                appName: agg.appName,
                bundlePath: agg.bundlePath,
                rxBytes: agg.rx,
                txBytes: agg.tx,
                lanRxBytes: agg.lanRx,
                lanTxBytes: agg.lanTx,
                isProxy: agg.isProxy
            )
        }

        activeProcs.sort { $0.sortScore > $1.sortScore }
        let frame = TrafficSampleFrame(
            timestamp: now,
            elapsedSeconds: elapsed,
            network: cachedNetwork,
            internetRxBytes: frameInternetRx,
            internetTxBytes: frameInternetTx,
            lanRxBytes: frameLanRx,
            lanTxBytes: frameLanTx,
            appDeltas: appDeltas,
            hostDeltas: Array(hostAggs.values),
            activeProcesses: activeProcs
        )
        onSample?(frame)
    }

    // MARK: - Line Parsers

    private func isSocketLine(_ line: String) -> Bool {
        line.hasPrefix("tcp4 ") || line.hasPrefix("tcp6 ") || line.hasPrefix("udp4 ") || line.hasPrefix("udp6 ")
    }

    private func parseProcessHeader(_ line: String) -> ParsedProcess? {
        // Parse from the right so commas inside process names do not break header parsing.
        let trimmed = line.hasSuffix(",") ? String(line.dropLast()) : line
        let parts = trimmed.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count >= 3 else { return nil }
        guard let rx = Int64(parts[parts.count - 2]),
              let tx = Int64(parts[parts.count - 1]) else { return nil }
        let namePid = parts[0..<(parts.count - 2)].joined(separator: ",")
        guard let dotIdx = namePid.lastIndex(of: ".") else { return nil }
        let pidStr = namePid[namePid.index(after: dotIdx)...]
        guard let pid = Int32(pidStr) else { return nil }
        let name = String(namePid[..<dotIdx])
        return ParsedProcess(key: ProcKey(pid: pid, name: name), rx: rx, tx: tx, sockets: [])
    }

    private func parseSocketLine(_ line: String) -> ParsedSocket? {
        let parts = line.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count >= 3 else { return nil }
        let descriptor = String(parts[0])
        guard let spIdx = descriptor.firstIndex(of: " ") else { return nil }
        let proto = String(descriptor[..<spIdx])
        let endpoints = descriptor[descriptor.index(after: spIdx)...]
        guard let arrowRange = endpoints.range(of: "<->") else { return nil }
        let localPart = String(endpoints[..<arrowRange.lowerBound])
        let remotePart = String(endpoints[arrowRange.upperBound...])

        let (lHost, lPort) = splitHostPort(localPart, isIPv6: proto.hasSuffix("6"))
        let (rHost, rPort) = splitHostPort(remotePart, isIPv6: proto.hasSuffix("6"))

        let rx = Int64(parts[1]) ?? 0
        let tx = Int64(parts[2]) ?? 0
        return ParsedSocket(
            key: descriptor,
            proto: proto,
            localHost: lHost,
            localPort: lPort,
            remoteHost: rHost,
            remotePort: rPort,
            rx: rx,
            tx: tx
        )
    }

    private func splitHostPort(_ raw: String, isIPv6: Bool) -> (String, UInt16) {
        if raw == "*:*" || raw == "*.*" { return ("*", 0) }
        let sep: Character = isIPv6 ? "." : ":"
        guard let idx = raw.lastIndex(of: sep) else { return (raw, 0) }
        var host = String(raw[..<idx])
        if let pct = host.firstIndex(of: "%") {
            host = String(host[..<pct])
        }
        let portStr = raw[raw.index(after: idx)...]
        let port = UInt16(portStr) ?? 0
        return (host, port)
    }

    private enum SocketClassification {
        case localOrLan
        case proxyInternet
        case directInternet(String)
    }

    private func classifySocket(_ s: ParsedSocket, proxyPorts: Set<UInt16>, isLocalDaemon: Bool) -> SocketClassification {
        if isLocalDaemon { return .localOrLan }
        let remote = s.remoteHost
        if remote.isEmpty || remote == "*" {
            // UDP sockets often have *:* remote when connected/multicast; treat mDNS/SSDP/NetBIOS ports as local
            if [5353, 137, 138, 1900, 5351, 3722].contains(Int(s.localPort)) {
                return .localOrLan
            }
            return .directInternet("UDP:\(s.localPort)")
        }

        // Loopback -> check if hitting local proxy port!
        if isLoopbackHost(remote) {
            if proxyPorts.contains(s.remotePort) {
                return .proxyInternet
            }
            return .localOrLan
        }

        // Fake-IP TUN range (198.18.0.0/15 used by Clash/Mihomo/Sing-box/Surge)
        if remote.hasPrefix("198.18.") || remote.hasPrefix("198.19.") {
            return .proxyInternet
        }

        // LAN / Link-local / Multicast
        if isPrivateOrLocalHost(remote) {
            return .localOrLan
        }

        return .directInternet(remote)
    }

    private func isLoopbackHost(_ host: String) -> Bool {
        host == "127.0.0.1" || host == "::1" || host == "localhost" || host.hasPrefix("127.")
    }

    private func isPrivateOrLocalHost(_ host: String) -> Bool {
        let h = host.lowercased()
        if h.hasPrefix("192.168.") || h.hasPrefix("10.") || h.hasPrefix("169.254.") { return true }
        if h.hasPrefix("fe80:") || h.hasPrefix("fc") || h.hasPrefix("fd") || h.hasPrefix("ff") { return true }
        if h.hasPrefix("172.") {
            let parts = h.split(separator: ".")
            if parts.count >= 2, let second = Int(parts[1]), (16...31).contains(second) {
                return true
            }
        }
        if h.hasPrefix("224.") || h.hasPrefix("239.") || h == "255.255.255.255" { return true }
        return false
    }

    // MARK: - Process -> App Bundle Resolution

    private func resolveApp(key: ProcKey) -> ResolvedApp {
        if let cached = pidCache[key] {
            return cached
        }
        let pid = key.pid
        let fallbackName = key.name

        var buf = [CChar](repeating: 0, count: 4096)
        let len = skylight_proc_pidpath(pid, &buf, UInt32(buf.count))
        let execPath = len > 0 ? String(cString: buf) : ""
        let execName = execPath.isEmpty ? fallbackName : URL(fileURLWithPath: execPath).lastPathComponent
        let lowerExec = execName.lowercased()
        let lowerFallback = fallbackName.lowercased()

        // Find outermost .app bundle (so Electron/WebKit helpers roll up to main app)
        var bundlePath = ""
        if !execPath.isEmpty {
            let url = URL(fileURLWithPath: execPath)
            let comps = url.pathComponents
            for i in 0..<comps.count {
                if comps[i].hasSuffix(".app") {
                    bundlePath = NSString.path(withComponents: Array(comps[0...i]))
                    break
                }
            }
        }

        var appName = execName.isEmpty ? fallbackName : execName
        var appID = lowerExec.isEmpty ? lowerFallback : lowerExec

        if !bundlePath.isEmpty {
            let bundleURL = URL(fileURLWithPath: bundlePath)
            if let bundle = Bundle(url: bundleURL) {
                if let bid = bundle.bundleIdentifier, !bid.isEmpty {
                    appID = bid
                } else {
                    appID = bundlePath
                }
                let display = (bundle.localizedInfoDictionary?["CFBundleDisplayName"] as? String)
                    ?? (bundle.infoDictionary?["CFBundleDisplayName"] as? String)
                    ?? (bundle.localizedInfoDictionary?["CFBundleName"] as? String)
                    ?? (bundle.infoDictionary?["CFBundleName"] as? String)
                    ?? bundleURL.deletingPathExtension().lastPathComponent
                if !display.isEmpty {
                    appName = display
                }
            } else {
                appID = bundlePath
                appName = bundleURL.deletingPathExtension().lastPathComponent
            }
        }

        let isProxy = Self.matchesProxyName(exec: execName, fallback: fallbackName, app: appName)
        let isLocalDaemon = Self.localOnlyDaemons.contains(lowerExec) || Self.localOnlyDaemons.contains(lowerFallback)

        let resolved = ResolvedApp(
            appID: appID,
            appName: appName,
            bundlePath: bundlePath,
            isProxy: isProxy,
            isLocalDaemon: isLocalDaemon
        )
        pidCache[key] = resolved
        return resolved
    }

    // MARK: - System Proxy & Active Network Detection

    private func refreshSystemProxyPorts() {
        lastProxyRefresh = Date()
        var ports = Set<UInt16>()
        if let dict = SCDynamicStoreCopyProxies(nil) as? [String: Any] {
            let keys = [
                (kSCPropNetProxiesHTTPEnable as String, kSCPropNetProxiesHTTPProxy as String, kSCPropNetProxiesHTTPPort as String),
                (kSCPropNetProxiesHTTPSEnable as String, kSCPropNetProxiesHTTPSProxy as String, kSCPropNetProxiesHTTPSPort as String),
                (kSCPropNetProxiesSOCKSEnable as String, kSCPropNetProxiesSOCKSProxy as String, kSCPropNetProxiesSOCKSPort as String)
            ]
            for (enableKey, hostKey, portKey) in keys {
                let enabled = (dict[enableKey] as? NSNumber)?.intValue == 1
                let host = (dict[hostKey] as? String)?.lowercased() ?? ""
                let port = (dict[portKey] as? NSNumber)?.uint16Value ?? 0
                if enabled && port > 0 && (host == "127.0.0.1" || host == "localhost" || host == "::1") {
                    ports.insert(port)
                }
            }
        }
        dynamicProxyPorts = ports
    }

    private func refreshActiveNetwork() {
        lastNetworkRefresh = Date()
        guard let store = SCDynamicStoreCreate(nil, "SkylightTraffic" as CFString, nil, nil) else { return }

        let ipv4Key = "State:/Network/Global/IPv4" as CFString
        let globalDict = SCDynamicStoreCopyValue(store, ipv4Key) as? [String: Any]
        var primaryIf = (globalDict?["PrimaryInterface"] as? String) ?? "en0"
        let router = (globalDict?["Router"] as? String) ?? ""

        // If primary interface is a VPN/TUN virtual interface (utun*), look up underlying physical interface
        if primaryIf.hasPrefix("utun") || primaryIf.hasPrefix("ppp") {
            if let physical = findPhysicalInterface(store: store) {
                primaryIf = physical
            }
        }

        // Determine interface hardware type via SCNetworkInterface
        var kind: TrafficNetworkKind = .other
        var displayName = primaryIf
        if let interfaces = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] {
            for iface in interfaces {
                guard let bsd = SCNetworkInterfaceGetBSDName(iface) as String?, bsd == primaryIf else { continue }
                let typeStr = (SCNetworkInterfaceGetInterfaceType(iface) as String?) ?? ""
                let localized = (SCNetworkInterfaceGetLocalizedDisplayName(iface) as String?) ?? bsd
                if typeStr == (kSCNetworkInterfaceTypeIEEE80211 as String) {
                    kind = .wifi
                    displayName = "Wi-Fi"
                } else if typeStr == (kSCNetworkInterfaceTypeEthernet as String) {
                    kind = .wired
                    displayName = localized.isEmpty ? "Ethernet" : localized
                } else {
                    displayName = localized
                }
                break
            }
        }

        // Check AirPort state for SSID (if available) or Hotspot subnet detection
        var ssid = ""
        let airportKey = "State:/Network/Interface/\(primaryIf)/AirPort" as CFString
        if let airDict = SCDynamicStoreCopyValue(store, airportKey) as? [String: Any] {
            if let s = airDict["SSID_STR"] as? String, !s.isEmpty {
                ssid = s
            }
        }

        let isHotspot = router.hasPrefix("172.20.10.") || router.hasPrefix("192.168.43.") || router.hasPrefix("192.168.137.")
        if isHotspot {
            kind = .hotspot
            displayName = ssid.isEmpty ? "Personal Hotspot" : ssid
        } else if !ssid.isEmpty {
            kind = .wifi
            displayName = ssid
        } else if kind == .wifi && !router.isEmpty {
            displayName = "Wi-Fi (\(router))"
        }

        let stableID: String
        if !ssid.isEmpty {
            stableID = "\(kind.rawValue):\(ssid)"
        } else if !router.isEmpty {
            stableID = "\(kind.rawValue):\(primaryIf):\(router)"
        } else {
            stableID = "\(kind.rawValue):\(primaryIf)"
        }

        cachedNetwork = TrafficNetworkInfo(
            id: stableID,
            name: displayName,
            kind: kind,
            interfaceName: primaryIf,
            gatewayMAC: router,
            lastSeen: Date()
        )
    }

    private func findPhysicalInterface(store: SCDynamicStore) -> String? {
        guard let interfaces = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] else { return nil }
        for iface in interfaces {
            guard let bsd = SCNetworkInterfaceGetBSDName(iface) as String?, bsd.hasPrefix("en") else { continue }
            let ipKey = "State:/Network/Interface/\(bsd)/IPv4" as CFString
            if let dict = SCDynamicStoreCopyValue(store, ipKey) as? [String: Any],
               let addrs = dict["Addresses"] as? [String], !addrs.isEmpty {
                return bsd
            }
        }
        return nil
    }
}
