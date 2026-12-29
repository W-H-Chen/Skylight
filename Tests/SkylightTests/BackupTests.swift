import Foundation

@MainActor func testBackups() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let suite = "Skylight.Backup.Tests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let monitor = QuotaMonitor(defaults: defaults, listenForChanges: false)
    let meter = Meter(previewTab: .settings, monitor: monitor)
    let layout = QuotaDisplayPreferences(showAll: true, dynamicAll: true, compact: true)
    monitor.displayPreferences = layout
    monitor.arrange(.quotaFirst)
    let demo = BackupSettings.capture(meter, selected: Set(BackupPart.settings))
    try demo.validate()
    precondition(demo.parts == Set(BackupPart.settings))
    let settings = BackupSettings.capture(meter, selected: [.quota])
    monitor.displayPreferences = .init(showAll: false)
    monitor.arrange(.activityFirst)
    let empty = BackupStores(air: nil, traffic: nil)
    let file = root.appendingPathComponent("fixture.skylightbackup")
    try BackupArchive.write(to: file, manifest: .init(settings: settings, history: []), stores: empty)
    let only = try BackupArchive.inspect(file)
    precondition(only.manifest.available == [.quota])
    let n = try BackupArchive.restore(file, preview: only, selected: [.quota], stores: empty)
    precondition(n == 0)
    try only.manifest.settings.apply(to: meter, selected: [.quota])
    precondition(monitor.displayPreferences == .init() && monitor.panels == .quotaFirst)
    precondition(demo.display?.dynamicAll == true && demo.display?.compact == true && demo.quota?.preferences == nil)
    var invalid = settings
    invalid.airSeconds = -1
    do {
        try BackupArchive.write(to: file, manifest: .init(settings: invalid, history: []), stores: empty)
        preconditionFailure("invalid refresh accepted")
    } catch BackupFailure.invalid {}
    let retained = try BackupArchive.inspect(file)
    precondition(retained.manifest.available == [.quota])
    let air = HistoryStore(url: root.appendingPathComponent("history.sqlite"))!
    let traffic = TrafficStore(url: root.appendingPathComponent("traffic.sqlite"))!
    let now = Date()
    air.record(["sensor": [Reading(text: "22", number: 22.6), Reading(text: "7", number: 7)]], at: now)
    traffic.upsertNetwork(.init(id: "wifi", name: "Test", kind: .wifi, interfaceName: "en0", gatewayMAC: "private-MAC", lastSeen: now))
    let rows = (0..<2500).map { i in
        TrafficBucketDelta(networkID: "wifi", appID: "test\(i)", appName: "DEMO\nApp", bundlePath: "/private-secret.app",
                           rxBytes: 123, txBytes: 45, lanRxBytes: 0, lanTxBytes: 0, isProxy: false)
    }
    traffic.recordBatch(appDeltas: rows, hostDeltas: [
        .init(networkID: "wifi", appID: "test1", domain: "example.test", host: "host.example.test", rxBytes: 1, txBytes: 2)
    ], at: now, sync: true)
    traffic.recordAlert(kind: "test", title: "流量", detail: "Demo 👋", at: now)
    let stores = BackupStores(air: air, traffic: traffic)
    try BackupArchive.write(to: file, manifest: .init(settings: .init(), history: [.trafficApps]), stores: stores)
    let appsOnly = try String(contentsOf: file, encoding: .utf8)
    precondition(!appsOnly.contains("private-MAC") && !appsOnly.contains("private-secret") && !appsOnly.contains("example.test"))
    let manifest = BackupManifest(settings: demo, history: Set(BackupPart.records))
    try BackupArchive.write(to: file, manifest: manifest, stores: stores)
    let snapshot = try BackupArchive.inspect(file)
    precondition(snapshot.manifest.available == Set(BackupPart.allCases))
    precondition(snapshot.breakdown.airRows == 2 && snapshot.breakdown.trafficAppsRows == 2500)
    precondition(snapshot.breakdown.trafficHostsRows == 1 && snapshot.breakdown.trafficAlertsRows == 1)
    precondition(snapshot.breakdown.selectedBytes([.air]) > 0 && snapshot.breakdown.totalBytes > 128 * 1024)
    let targetAir = HistoryStore(url: root.appendingPathComponent("other-air.sqlite"))!
    let targetTraffic = TrafficStore(url: root.appendingPathComponent("other-traffic.sqlite"))!
    targetAir.record(["sensor": [Reading(text: "11", number: 11)]], at: now)
    let dest = BackupStores(air: targetAir, traffic: targetTraffic)
    let original = try Data(contentsOf: file)
    precondition(original.count > 128 * 1024)
    try BackupArchive.write(to: file, manifest: .init(settings: .init(), history: [.air]), stores: stores)
    do {
        _ = try BackupArchive.restore(file, preview: snapshot, selected: [.air], stores: dest)
        preconditionFailure("accepted a different valid backup after preview")
    } catch BackupFailure.invalid {}
    precondition(targetAir.rowCount() == 1)
    try Data(original.dropLast(10)).write(to: file)
    do {
        _ = try BackupArchive.restore(file, preview: snapshot, selected: snapshot.manifest.available, stores: dest)
        preconditionFailure("truncated archive accepted")
    } catch BackupFailure.invalid {}
    precondition(targetAir.rowCount() == 1 && targetTraffic.tableCounts().apps == 0)
    var changed = original
    let domain = changed.range(of: Data("example.test".utf8))!
    changed[domain.lowerBound] = 120 // still valid JSON, incorrect checksum
    try changed.write(to: file)
    do {
        _ = try BackupArchive.restore(file, preview: snapshot, selected: [.air], stores: dest)
        preconditionFailure("corruption in an unselected section went unnoticed")
    } catch BackupFailure.invalid {}
    precondition(targetAir.rowCount() == 1)
    try original.write(to: file)
    let inserted = try BackupArchive.restore(file, preview: snapshot, selected: [.air], stores: .init(air: targetAir, traffic: nil))
    precondition(inserted == 1 && targetAir.rowCount() == 2 && targetTraffic.tableCounts().apps == 0)
    precondition(targetAir.points(device: "sensor", metric: 0, range: .day).first?.average == 11)
    precondition(targetAir.points(device: "sensor", metric: 1, range: .day).first?.average == 7)
    _ = try BackupArchive.restore(file, preview: snapshot, selected: [.trafficAlerts], stores: dest)
    precondition(targetTraffic.tableCounts() == (0,0,1))
    _ = try BackupArchive.restore(file, preview: snapshot, selected: snapshot.manifest.available, stores: dest)
    let duplicates = try BackupArchive.restore(file, preview: snapshot, selected: snapshot.manifest.available, stores: dest)
    precondition(duplicates == 0 && targetTraffic.tableCounts() == (2500,1,1))
    precondition(targetTraffic.networks().first?.name == "Test")
    print("PASS: backup categories, preferences, streaming, privacy, truncation rejection, conflicts and repeat restore")
}
