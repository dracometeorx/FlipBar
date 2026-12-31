import AppKit
import Foundation
import IOKit
import IOKit.ps

struct BatterySnapshot: Equatable {
  var hasBattery: Bool = false
  var percentage: Int = 100
  var isPluggedIn: Bool = false
  var isCharging: Bool = false
  var isFullyCharged: Bool = false
  var isLowPowerMode: Bool = false
  var timeToEmptyMinutes: Int? = nil
  var timeToFullMinutes: Int? = nil
  var maxCapacityMah: Int? = nil
  var designCapacityMah: Int? = nil
  var cycleCount: Int? = nil
  var voltageMV: Int? = nil
  var amperageMA: Int? = nil
  var powerWatts: Double? = nil
  var temperatureC: Double? = nil
  var adapterWatts: Int? = nil

  var visualState: BatteryVisualState {
    BatteryDisplayMath.visualState(
      percentage: percentage,
      isPluggedIn: isPluggedIn,
      isCharging: isCharging,
      isFullyCharged: isFullyCharged,
      isLowPowerMode: isLowPowerMode
    )
  }

  var iconOverlay: BatteryIconOverlay {
    BatteryDisplayMath.iconOverlay(isPluggedIn: isPluggedIn, isCharging: isCharging)
  }

  var menuBarSubtitle: String? {
    BatteryDisplayMath.menuBarSubtitle(
      percentage: percentage,
      isPluggedIn: isPluggedIn,
      isCharging: isCharging,
      isFullyCharged: isFullyCharged,
      timeToEmpty: timeToEmptyMinutes,
      timeToFull: timeToFullMinutes
    )
  }

  var healthPercent: Int? {
    BatteryDisplayMath.healthPercent(
      maxCapacityMah: maxCapacityMah,
      designCapacityMah: designCapacityMah
    )
  }

  var voltageVolts: Double? {
    guard let mv = voltageMV, mv > 0 else { return nil }
    return Double(mv) / 1000.0
  }

  var statusLabel: String {
    if isLowPowerMode { return L10n.tr("battery.status.lowPower") }
    if isCharging { return L10n.tr("battery.status.charging") }
    if isPluggedIn {
      return (isFullyCharged || percentage >= 100)
        ? L10n.tr("battery.status.charged")
        : L10n.tr("battery.status.pluggedIn")
    }
    return L10n.tr("battery.status.onBattery")
  }

  var sourceLabel: String {
    if isPluggedIn {
      if let watts = adapterWatts, watts > 0 {
        return L10n.tr("battery.detail.source.adapterWatts", watts)
      }
      return L10n.tr("battery.detail.source.adapter")
    }
    return L10n.tr("battery.detail.source.battery")
  }
}

struct BatteryProcessItem: Identifiable, Equatable {
  let pid: pid_t
  let name: String
  let cpuPercent: Double
  let icon: NSImage?

  var id: pid_t { pid }

  static func == (lhs: BatteryProcessItem, rhs: BatteryProcessItem) -> Bool {
    lhs.pid == rhs.pid && lhs.name == rhs.name
      && abs(lhs.cpuPercent - rhs.cpuPercent) < 0.05
  }
}

enum BatteryReader {
  static func read() -> BatterySnapshot {
    var snap = BatterySnapshot()
    snap.isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled

    // 1. Public IOPS power source info
    if let infoRef = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
      let listRef = IOPSCopyPowerSourcesList(infoRef)?.takeRetainedValue() as? [CFTypeRef]
    {
      for ps in listRef {
        guard let desc = IOPSGetPowerSourceDescription(infoRef, ps)?.takeUnretainedValue() as? [String: Any]
        else { continue }
        let type = desc[kIOPSTypeKey as String] as? String
        if let type, type != kIOPSInternalBatteryType { continue }

        snap.hasBattery = true
        let current = (desc[kIOPSCurrentCapacityKey as String] as? NSNumber)?.intValue ?? 0
        let maxCap = (desc[kIOPSMaxCapacityKey as String] as? NSNumber)?.intValue ?? 100
        if maxCap > 0 {
          snap.percentage = min(100, max(0, Int((Double(current) / Double(maxCap) * 100.0).rounded())))
        }
        let state = desc[kIOPSPowerSourceStateKey as String] as? String
        snap.isPluggedIn = (state == kIOPSACPowerValue)
        snap.isCharging = (desc[kIOPSIsChargingKey as String] as? Bool) ?? false
        snap.isFullyCharged = (desc[kIOPSIsChargedKey as String] as? Bool) ?? false

        if let tte = (desc[kIOPSTimeToEmptyKey as String] as? NSNumber)?.intValue,
          tte > 0, tte <= 1440
        {
          snap.timeToEmptyMinutes = tte
        }
        if let ttf = (desc[kIOPSTimeToFullChargeKey as String] as? NSNumber)?.intValue,
          ttf > 0, ttf <= 1440
        {
          snap.timeToFullMinutes = ttf
        }
        break
      }
    }

    // 2. Hardware telemetry from AppleSmartBattery (best-effort)
    let matching = IOServiceMatching("AppleSmartBattery")
    let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
    if service != IO_OBJECT_NULL {
      defer { IOObjectRelease(service) }
      var propsRef: Unmanaged<CFMutableDictionary>?
      if IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
        let props = propsRef?.takeRetainedValue() as? [String: Any]
      {
        if !snap.hasBattery {
          snap.hasBattery = (props["BatteryInstalled"] as? Bool) ?? false
        }
        let batteryData = props["BatteryData"] as? [String: Any]
        let telemetry = props["PowerTelemetryData"] as? [String: Any]
        let adapter = props["AdapterDetails"] as? [String: Any]

        let rawMax = intValue(props["AppleRawMaxCapacity"])
          ?? intValue(props["NominalChargeCapacity"])
          ?? intValue(batteryData?["AppleRawMaxCapacity"])
          ?? intValue(props["MaxCapacity"]).flatMap { $0 > 100 ? $0 : nil }
        snap.maxCapacityMah = rawMax

        let design = intValue(props["DesignCapacity"])
          ?? intValue(batteryData?["DesignCapacity"])
        snap.designCapacityMah = design

        snap.cycleCount = intValue(props["CycleCount"]) ?? intValue(batteryData?["CycleCount"])

        let mv = intValue(props["Voltage"]) ?? intValue(batteryData?["Voltage"])
        snap.voltageMV = mv

        let ma = signedIntValue(props["InstantAmperage"]) ?? signedIntValue(props["Amperage"])
        snap.amperageMA = ma

        let sysLoadMW = intValue(telemetry?["SystemLoad"])
        snap.powerWatts = BatteryDisplayMath.powerWatts(
          systemLoadMilliwatts: sysLoadMW,
          voltageMV: mv,
          amperageMA: ma
        )

        var rawTemp = intValue(props["Temperature"]) ?? intValue(batteryData?["Temperature"])
        if rawTemp == nil {
          rawTemp = readPackTemperature()
        }
        snap.temperatureC = BatteryDisplayMath.temperatureCelsius(raw: rawTemp)

        snap.adapterWatts = intValue(adapter?["Watts"])

        if snap.timeToEmptyMinutes == nil,
          let avgEmpty = intValue(props["AvgTimeToEmpty"]),
          avgEmpty > 0, avgEmpty < 65535
        {
          snap.timeToEmptyMinutes = avgEmpty
        }
        if snap.timeToFullMinutes == nil,
          let avgFull = intValue(props["AvgTimeToFull"]),
          avgFull > 0, avgFull < 65535
        {
          snap.timeToFullMinutes = avgFull
        }

        if let fully = props["FullyCharged"] as? Bool, fully {
          snap.isFullyCharged = true
        }
        if let ext = props["ExternalConnected"] as? Bool {
          snap.isPluggedIn = snap.isPluggedIn || ext
        }
      }
    }

    return snap
  }

  private static func readPackTemperature() -> Int? {
    let service = IOServiceGetMatchingService(
      kIOMainPortDefault, IOServiceNameMatching("AppleSmartBatteryPack"))
    guard service != IO_OBJECT_NULL else { return nil }
    defer { IOObjectRelease(service) }
    guard
      let val = IORegistryEntryCreateCFProperty(
        service, "BatteryData" as CFString, kCFAllocatorDefault, 0)?
        .takeRetainedValue() as? [String: Any]
    else { return nil }
    return intValue(val["Temperature"])
  }

  private static func intValue(_ raw: Any?) -> Int? {
    guard let num = raw as? NSNumber else { return nil }
    let v = num.int64Value
    return v > Int64(Int.max) || v < Int64(Int.min) ? nil : Int(v)
  }

  private static func signedIntValue(_ raw: Any?) -> Int? {
    guard let num = raw as? NSNumber else { return nil }
    let signed = Int64(bitPattern: num.uint64Value)
    return Int(clamping: signed)
  }
}

private var gPowerSourceCallback: (() -> Void)?

private func batteryPowerSourceChanged(_ context: UnsafeMutableRawPointer?) {
  DispatchQueue.main.async {
    gPowerSourceCallback?()
  }
}

@MainActor final class BatteryMonitor: ObservableObject {
  @Published private(set) var snapshot: BatterySnapshot = BatteryReader.read()
  @Published private(set) var history: [BatteryHistorySample] = []
  @Published private(set) var topProcesses: [BatteryProcessItem] = []
  @Published private(set) var isLoadingProcesses = false
  @Published private(set) var isTogglingLowPowerMode = false

  var onSnapshotChanged: ((BatterySnapshot) -> Void)?
  var onProcessesChanged: (() -> Void)?

  private let historyKey = "batteryHistoryV1"
  private var refreshTimer: Timer?
  private var processTimer: Timer?
  private var runLoopSource: CFRunLoopSource?
  private var powerStateObserver: NSObjectProtocol?
  private var isPopoverOpen = false
  private var isReadingProcesses = false
  private var isStarted = false

  init() {
    if let data = UserDefaults.standard.data(forKey: historyKey),
      let decoded = try? JSONDecoder().decode([BatteryHistorySample].self, from: data)
    {
      history = decoded
    }
    recordHistorySample(for: snapshot)
  }

  func start() {
    guard !isStarted else { return }
    isStarted = true
    refresh()

    gPowerSourceCallback = { [weak self] in
      self?.refresh()
    }
    if let source = IOPSNotificationCreateRunLoopSource(batteryPowerSourceChanged, nil)?
      .takeRetainedValue()
    {
      runLoopSource = source
      CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    powerStateObserver = NotificationCenter.default.addObserver(
      forName: .NSProcessInfoPowerStateDidChange,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      Task { @MainActor in
        self?.refresh()
      }
    }

    refreshTimer?.invalidate()
    refreshTimer = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
      Task { @MainActor in
        self?.refresh()
      }
    }
  }

  func stop() {
    isStarted = false
    setPopoverOpen(false)
    refreshTimer?.invalidate()
    refreshTimer = nil
    if let source = runLoopSource {
      CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
      runLoopSource = nil
    }
    gPowerSourceCallback = nil
    if let observer = powerStateObserver {
      NotificationCenter.default.removeObserver(observer)
      powerStateObserver = nil
    }
  }

  func refresh() {
    let next = BatteryReader.read()
    snapshot = next
    recordHistorySample(for: next)
    onSnapshotChanged?(next)
  }

  func setLowPowerMode(_ enable: Bool) {
    guard !isTogglingLowPowerMode else { return }
    isTogglingLowPowerMode = true
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      _ = Self.executeSetLowPowerMode(enable)
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.isTogglingLowPowerMode = false
        self.refresh()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
          self?.refresh()
        }
      }
    }
  }

  private nonisolated static func executeSetLowPowerMode(_ enable: Bool) -> Bool {
    let flag = enable ? "1" : "0"

    let sudoProc = Process()
    sudoProc.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
    sudoProc.arguments = ["-n", "/usr/bin/pmset", "-a", "lowpowermode", flag]
    sudoProc.standardOutput = FileHandle.nullDevice
    sudoProc.standardError = FileHandle.nullDevice
    if (try? sudoProc.run()) != nil {
      sudoProc.waitUntilExit()
      if sudoProc.terminationStatus == 0 {
        return true
      }
    }

    let osaProc = Process()
    osaProc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    osaProc.arguments = [
      "-e",
      "do shell script \"/usr/bin/pmset -a lowpowermode \(flag)\" with administrator privileges",
    ]
    osaProc.standardOutput = FileHandle.nullDevice
    osaProc.standardError = FileHandle.nullDevice
    do {
      try osaProc.run()
      osaProc.waitUntilExit()
      return osaProc.terminationStatus == 0
    } catch {
      return false
    }
  }

  func setPopoverOpen(_ open: Bool) {
    isPopoverOpen = open
    if open {
      refresh()
      isLoadingProcesses = topProcesses.isEmpty
      refreshTopProcesses()
      processTimer?.invalidate()
      processTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
        Task { @MainActor in
          self?.refresh()
          self?.refreshTopProcesses()
        }
      }
    } else {
      processTimer?.invalidate()
      processTimer = nil
    }
  }

  private func recordHistorySample(for snap: BatterySnapshot) {
    guard snap.hasBattery else { return }
    let sample = BatteryHistorySample(
      timestamp: Date().timeIntervalSince1970,
      level: snap.percentage,
      isCharging: snap.isCharging,
      isLowPower: snap.isLowPowerMode
    )
    let updated = BatteryDisplayMath.appendHistory(history, sample: sample)
    guard updated != history else { return }
    history = updated
    if let data = try? JSONEncoder().encode(updated) {
      UserDefaults.standard.set(data, forKey: historyKey)
    }
  }

  private func refreshTopProcesses() {
    guard isPopoverOpen, !isReadingProcesses else { return }
    isReadingProcesses = true
    DispatchQueue.global(qos: .utility).async { [weak self] in
      let parsed = Self.queryTopProcesses()
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.isReadingProcesses = false
        self.isLoadingProcesses = false
        guard self.isPopoverOpen else { return }
        self.topProcesses = parsed.map { entry in
          let appIcon = NSRunningApplication(processIdentifier: entry.pid)?.icon
            ?? NSWorkspace.shared.icon(forFile: entry.path)
          appIcon.size = NSSize(width: 16, height: 16)
          return BatteryProcessItem(
            pid: entry.pid,
            name: entry.name,
            cpuPercent: entry.cpu,
            icon: appIcon
          )
        }
        self.onProcessesChanged?()
      }
    }
  }

  private struct RawProcessEntry {
    let pid: pid_t
    let name: String
    let path: String
    let cpu: Double
  }

  private nonisolated static func queryTopProcesses() -> [RawProcessEntry] {
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/bin/ps")
    proc.arguments = ["-axo", "pid=,pcpu=,comm="]
    let pipe = Pipe()
    proc.standardOutput = pipe
    proc.standardError = FileHandle.nullDevice
    do {
      try proc.run()
    } catch {
      return []
    }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    proc.waitUntilExit()
    guard let text = String(data: data, encoding: .utf8) else { return [] }

    var entries: [RawProcessEntry] = []
    for line in text.split(separator: "\n") {
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      guard !trimmed.isEmpty else { continue }
      let parts = trimmed.split(maxSplits: 2, whereSeparator: { $0.isWhitespace })
      guard parts.count == 3,
        let pidInt = Int32(parts[0]),
        let cpu = Double(parts[1]),
        cpu >= 0.1
      else { continue }
      let fullPath = String(parts[2]).trimmingCharacters(in: .whitespaces)
      let name = URL(fileURLWithPath: fullPath).lastPathComponent
      guard !name.isEmpty else { continue }
      entries.append(RawProcessEntry(pid: pidInt, name: name, path: fullPath, cpu: cpu))
    }
    entries.sort { $0.cpu > $1.cpu }
    return Array(entries.prefix(6))
  }
}
