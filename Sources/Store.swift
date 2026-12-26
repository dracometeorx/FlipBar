import AppKit
import SwiftUI

@MainActor final class Store: ObservableObject {
  private let defaults = UserDefaults.standard
  private let lease = FBVisibility()
  private var current: [String]?
  private var stickyAllowed = Set<String>()
  private var revision = 0
  private var pending = false
  private var usedIDs = Set<String>()
  private var timer: Timer?
  private var focusTimer: Timer?
  private var refreshWork: DispatchWorkItem?
  private var stale = false
  private var scanningFocus = false
  private var recaptureInProgress = false
  private let scanner = OperationQueue()
  @Published var entries: [Extra] = []
  @Published var layout = Layout(UserDefaults.standard.stringArray(forKey: "order") ?? [])
  @Published var trusted = MenuAccess.trusted()
  @Published var screenCaptureGranted = ScreenCaptureAccess.granted()
  @Published var liveIcons: [String: NSImage] = [:]
  @Published var capturingIcons = false
  @Published var focusInfo: FocusInfo = .inactive
  @Published var scanning = false
  @Published var conflict: String?
  @Published var message: String?
  @Published var enabled = UserDefaults.standard.bool(forKey: "enabled")
  @Published var scroll = UserDefaults.standard.bool(forKey: "scroll")
  @Published var autoClose = UserDefaults.standard.object(forKey: "autoClose") as? Bool ?? true
  @Published var settingsSection: SettingsSection = .general
  @Published var settingsSearchText: String = ""
  @Published var hoveredTileID: String?
  @Published var hoveredRowID: String?
  @Published var active = false
  @Published var swapped = false
  @Published var appearance: AppearanceConfig
  @Published var barMaxWidth: CGFloat = 540
  var close: () -> Void = {}
  var closeImmediate: () -> Void = {}
  var show: () -> Void = {}
  var changeWheel: () -> Void = {}
  var appearanceChanged: () -> Void = {}
  var focusChanged: () -> Void = {}
  var swapStateChanged: () -> Void = {}
  var openSettingsWindow: (SettingsSection) -> Void = { _ in }

  var isSwapMode: Bool { appearance.panelStyle == .swap }

  func openSettings(_ section: SettingsSection = .general) {
    settingsSection = section
    close()
    openSettingsWindow(section)
  }

  func itemCount(for bundle: String) -> Int {
    entries.filter { $0.bundle == bundle }.count
  }

  init() {
    let d = UserDefaults.standard
    let style = PanelStyle(rawValue: d.string(forKey: "panelStyle") ?? "") ?? .grid
    let storedCols = d.object(forKey: "gridColumns") as? Int ?? 4
    let iconSize = IconSize(rawValue: d.string(forKey: "iconSize") ?? "") ?? .regular
    let barShowLabels = d.bool(forKey: "barShowLabels")
    let menuBarIcon = MenuBarIcon(rawValue: d.string(forKey: "menuBarIcon") ?? "") ?? .chevron
    let showCountBadge = d.bool(forKey: "showCountBadge")
    let animateTransitions = d.object(forKey: "animateTransitions") as? Bool ?? true
    let captureLiveIcons = d.object(forKey: "captureLiveIcons") as? Bool ?? true
    let showFocusProxy = d.object(forKey: "showFocusProxy") as? Bool ?? true
    appearance = AppearanceConfig(
      panelStyle: style,
      gridColumns: AppearanceConfig.clampColumns(storedCols),
      iconSize: iconSize,
      barShowLabels: barShowLabels,
      menuBarIcon: menuBarIcon,
      showCountBadge: showCountBadge,
      animateTransitions: animateTransitions,
      captureLiveIcons: captureLiveIcons,
      showFocusProxy: showFocusProxy
    )
  }

  let installed = Bundle.main.bundleURL.resolvingSymlinksInPath().path.hasPrefix("/Applications/")
  let supported =
    ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 27
    && FBVisibility.checkConfiguration()
  var apps: [NSRunningApplication] { NSWorkspace.shared.runningApplications }
  var chosen: [Extra] {
    layout.order.flatMap { id in entries.filter { $0.bundle == id } }
  }
  var hiddenCount: Int { chosen.count }
  var canEnable: Bool { installed && supported && trusted && conflict == nil && !chosen.isEmpty }
  var caution: String? {
    if let conflict { return "先退出 \(conflict)，避免两个工具同时调整菜单栏。" }
    if !installed { return "预览模式。请退出并把 FoldBar 移到「应用程序」后再开启收纳。" }
    if !supported { return "系统不支持收纳，仅提供菜单快捷入口。" }
    return nil
  }

  func liveIcon(for entry: Extra) -> NSImage? {
    guard appearance.captureLiveIcons else { return nil }
    return liveIcons[entry.iconKey] ?? liveIcons[entry.fallbackIconKey]
  }

  func start() {
    scanner.maxConcurrentOperationCount = 4
    scanner.qualityOfService = .utility
    let center = NSWorkspace.shared.notificationCenter
    for event in [
      NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
      NSWorkspace.didWakeNotification,
    ] {
      center.addObserver(self, selector: #selector(changed), name: event, object: nil)
    }
    timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
      Task { @MainActor in
        guard let self else { return }
        let scGranted = ScreenCaptureAccess.granted()
        if self.screenCaptureGranted != scGranted {
          self.screenCaptureGranted = scGranted
        }
        let nowIDs = self.runningIDs()
        let hiddenNow = nowIDs.intersection(self.layout.order)
        let hiddenPrev = self.usedIDs.intersection(self.layout.order)
        if self.trusted != MenuAccess.trusted()
          || (self.enabled && (!nowIDs.isSubset(of: self.usedIDs) || hiddenNow != hiddenPrev))
        {
          self.refresh()
        }
      }
    }
    focusTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
      Task { @MainActor in
        guard let self else { return }
        if self.trusted && self.appearance.showFocusProxy {
          self.refreshFocus()
        }
      }
    }
    refresh()
  }

  @objc private func changed() {
    refreshWork?.cancel()
    let work = DispatchWorkItem { [weak self] in self?.refresh() }
    refreshWork = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: work)
  }

  private func runningIDs() -> Set<String> { Set(apps.compactMap(\.bundleIdentifier)) }

  private func manager() -> String? {
    let names = [
      "Drop Down", "DropDown", "Ice", "Icey", "Thaw", "Bartender", "Bartender 6",
      "Bartender 7", "Hidden Bar", "Barbee", "iBar", "baaar", "SmartHiddenBar",
    ]
    return apps.first { app in
      names.contains(app.localizedName ?? "")
        || ["com.jordanbaird.Ice", "com.ahyasinsab.drop-down"].contains(app.bundleIdentifier ?? "")
    }?.localizedName
  }

  func refreshFocus() {
    guard trusted, !scanningFocus else { return }
    scanningFocus = true
    DispatchQueue.global(qos: .utility).async { [weak self] in
      let info = MenuAccess.scanFocus()
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.scanningFocus = false
        if self.focusInfo != info {
          self.focusInfo = info
          self.focusChanged()
        }
      }
    }
  }

  func refresh() {
    trusted = MenuAccess.trusted()
    screenCaptureGranted = ScreenCaptureAccess.granted()
    conflict = manager()
    if !trusted || conflict != nil {
      if swapped {
        swapped = false
        swapStateChanged()
      }
      if enabled { setEnabled(false) }
      if !trusted {
        entries = []
        if focusInfo != .inactive {
          focusInfo = .inactive
          focusChanged()
        }
        return
      }
    }
    if appearance.showFocusProxy {
      refreshFocus()
    }
    if scanning {
      stale = true
      return
    }
    scanning = true
    let work = apps.compactMap { app -> (String, pid_t, String)? in
      guard let id = app.bundleIdentifier, Layout.eligible(id), !app.isTerminated else {
        return nil
      }
      return (id, app.processIdentifier, app.localizedName ?? id)
    }
    let group = DispatchGroup()
    let batch = Batch()
    for (id, pid, name) in work {
      group.enter()
      scanner.addOperation {
        defer { group.leave() }
        batch.add(MenuAccess.scan(id, pid, name))
      }
    }
    group.notify(queue: .main) { [weak self] in
      guard let self else { return }
      self.scanning = false
      if self.stale {
        self.stale = false
        self.refresh()
        return
      }
      guard MenuAccess.trusted() else {
        self.refresh()
        return
      }
      let result = batch.results().sorted {
        if $0.bundle == $1.bundle { return ($0.pid, $0.index) < ($1.pid, $1.index) }
        return $0.name.localizedStandardCompare($1.name) == .orderedAscending
      }
      if self.entries != result { self.entries = result }
      if !self.recaptureInProgress {
        self.updateVisibility()
        self.captureVisibleIconsIfNeeded(from: self.entries)
      }
      self.appearanceChanged()
    }
  }

  func captureVisibleIconsIfNeeded(from snapshot: [Extra]) {
    guard appearance.captureLiveIcons, screenCaptureGranted, !active, !enabled, !capturingIcons,
      !snapshot.isEmpty
    else { return }
    capturingIcons = true
    Task { @MainActor [weak self] in
      let captured = await LiveIconCapture.capture(items: snapshot)
      guard let self else { return }
      self.capturingIcons = false
      if !captured.isEmpty {
        for (key, img) in captured {
          self.liveIcons[key] = img
        }
      }
    }
  }

  func recaptureLiveIcons() {
    let granted = ScreenCaptureAccess.granted()
    screenCaptureGranted = granted
    guard granted else {
      ScreenCaptureAccess.request()
      return
    }
    guard !capturingIcons, !recaptureInProgress, trusted else { return }
    if !active {
      let currentEntries = entries
      if currentEntries.isEmpty {
        refresh()
      } else {
        capturingIcons = true
        Task { @MainActor [weak self] in
          let fresh = await self?.scanEntriesNow() ?? currentEntries
          guard let self else { return }
          if !fresh.isEmpty { self.entries = fresh }
          let captured = await LiveIconCapture.capture(items: fresh)
          for (key, img) in captured {
            self.liveIcons[key] = img
          }
          self.capturingIcons = false
        }
      }
      return
    }

    // Temporarily lift restriction briefly to capture real rendered menu bar icons, then restore.
    recaptureInProgress = true
    capturingIcons = true
    lease.stop()
    current = nil
    pending = false
    Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: 350_000_000)
      guard let self else { return }
      let fresh = await self.scanEntriesNow()
      if !fresh.isEmpty { self.entries = fresh }
      let captured = await LiveIconCapture.capture(items: fresh)
      for (key, img) in captured {
        self.liveIcons[key] = img
      }
      self.recaptureInProgress = false
      self.capturingIcons = false
      self.updateVisibility()
      self.appearanceChanged()
      self.focusChanged()
    }
  }

  private func scanEntriesNow() async -> [Extra] {
    let work = apps.compactMap { app -> (String, pid_t, String)? in
      guard let id = app.bundleIdentifier, Layout.eligible(id), !app.isTerminated else {
        return nil
      }
      return (id, app.processIdentifier, app.localizedName ?? id)
    }
    return await withCheckedContinuation { continuation in
      let group = DispatchGroup()
      let batch = Batch()
      for (id, pid, name) in work {
        group.enter()
        scanner.addOperation {
          defer { group.leave() }
          batch.add(MenuAccess.scan(id, pid, name))
        }
      }
      group.notify(queue: .main) {
        let sorted = batch.results().sorted {
          if $0.bundle == $1.bundle { return ($0.pid, $0.index) < ($1.pid, $1.index) }
          return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        continuation.resume(returning: sorted)
      }
    }
  }

  func toggle(_ id: String) {
    layout.toggle(id)
    save()
    stickyAllowed.subtract(layout.order)
    if layout.order.isEmpty { setEnabled(false) } else { updateVisibility() }
    appearanceChanged()
  }

  func move(_ id: String, _ delta: Int) {
    layout.move(id, delta)
    save()
  }

  private func save() { defaults.set(layout.order, forKey: "order") }

  func setPanelStyle(_ style: PanelStyle) {
    appearance.panelStyle = style
    defaults.set(style.rawValue, forKey: "panelStyle")
    if style != .swap && swapped {
      swapped = false
      updateVisibility()
      swapStateChanged()
    }
    appearanceChanged()
  }

  func setSwapped(_ value: Bool) {
    guard !value || (enabled && canEnable && isSwapMode) else { return }
    guard swapped != value else { return }
    swapped = value
    updateVisibility()
    appearanceChanged()
    focusChanged()
    swapStateChanged()
  }

  func toggleSwap() {
    setSwapped(!swapped)
  }

  func setGridColumns(_ columns: Int) {
    let clamped = AppearanceConfig.clampColumns(columns)
    appearance.gridColumns = clamped
    defaults.set(clamped, forKey: "gridColumns")
    appearanceChanged()
  }

  func setIconSize(_ size: IconSize) {
    appearance.iconSize = size
    defaults.set(size.rawValue, forKey: "iconSize")
    appearanceChanged()
  }

  func setBarShowLabels(_ value: Bool) {
    appearance.barShowLabels = value
    defaults.set(value, forKey: "barShowLabels")
    appearanceChanged()
  }

  func setMenuBarIcon(_ icon: MenuBarIcon) {
    appearance.menuBarIcon = icon
    defaults.set(icon.rawValue, forKey: "menuBarIcon")
    appearanceChanged()
  }

  func setShowCountBadge(_ value: Bool) {
    appearance.showCountBadge = value
    defaults.set(value, forKey: "showCountBadge")
    appearanceChanged()
  }

  func setAnimateTransitions(_ value: Bool) {
    appearance.animateTransitions = value
    defaults.set(value, forKey: "animateTransitions")
    appearanceChanged()
  }

  func setCaptureLiveIcons(_ value: Bool) {
    appearance.captureLiveIcons = value
    defaults.set(value, forKey: "captureLiveIcons")
    screenCaptureGranted = ScreenCaptureAccess.granted()
    if value && screenCaptureGranted && !active {
      captureVisibleIconsIfNeeded(from: entries)
    }
    appearanceChanged()
  }

  func setShowFocusProxy(_ value: Bool) {
    appearance.showFocusProxy = value
    defaults.set(value, forKey: "showFocusProxy")
    if value && trusted {
      refreshFocus()
    }
    focusChanged()
  }

  func setScroll(_ value: Bool) {
    scroll = value
    defaults.set(value, forKey: "scroll")
    changeWheel()
  }

  func setClose(_ value: Bool) {
    autoClose = value
    defaults.set(value, forKey: "autoClose")
  }

  func setEnabled(_ value: Bool) {
    if value { conflict = manager() }
    let shouldEnable = value && canEnable
    if shouldEnable && !active && appearance.captureLiveIcons && screenCaptureGranted
      && !recaptureInProgress && !capturingIcons
    {
      capturingIcons = true
      let snapshot = entries
      Task { @MainActor [weak self] in
        let captured = await LiveIconCapture.capture(items: snapshot)
        guard let self else { return }
        for (key, img) in captured {
          self.liveIcons[key] = img
        }
        self.capturingIcons = false
        self.enabled = self.canEnable
        self.defaults.set(self.enabled, forKey: "enabled")
        self.message = nil
        self.updateVisibility()
        self.appearanceChanged()
        self.focusChanged()
      }
      return
    }
    enabled = shouldEnable
    defaults.set(enabled, forKey: "enabled")
    if !enabled && swapped {
      swapped = false
      swapStateChanged()
    }
    message = nil
    updateVisibility()
    appearanceChanged()
    focusChanged()
  }

  private func releaseLease() {
    revision += 1
    stickyAllowed.removeAll()
    lease.stop()
    current = nil
    pending = false
    active = false
    appearanceChanged()
    focusChanged()
  }

  func stop() {
    swapped = false
    releaseLease()
    swapStateChanged()
  }

  private func failed(_ note: String) {
    setEnabled(false)
    message = note
  }

  private func updateVisibility() {
    usedIDs = runningIDs()
    conflict = manager()
    trusted = MenuAccess.trusted()
    let ids = layout.allowList(
      running: usedIDs, detected: Set(entries.map(\.bundle)), enabled: enabled && supported,
      trusted: trusted, conflict: conflict != nil, installed: installed,
      stickyAllowed: stickyAllowed,
      swapped: swapped)
    guard let ids else {
      if swapped && enabled && canEnable {
        releaseLease()
      } else {
        stop()
      }
      return
    }
    guard ids != current else { return }
    // Keep the previous assertion active while the new allowlist activates (new-before-old swap).
    if !swapped {
      stickyAllowed.formUnion(ids)
      stickyAllowed.subtract(layout.order)
    }
    revision += 1
    current = ids
    let ticket = revision
    pending = true
    let sent = lease.begin(ids) { [weak self] success in
      guard let self, self.revision == ticket else { return }
      self.pending = false
      if success {
        self.active = true
        self.appearanceChanged()
        self.focusChanged()
      } else {
        self.failed("系统拒绝了收纳请求，已解除隐藏。")
      }
    }
    if !sent {
      failed("收纳接口不可用，已恢复显示。")
      return
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
      guard let self, self.pending, self.revision == ticket else { return }
      self.failed("系统响应超时，已恢复显示。")
    }
  }

  func press(_ entry: Extra) {
    closeImmediate()
    DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.12) { [weak self] in
      let success = MenuAccess.open(entry)
      if !success {
        DispatchQueue.main.async { [weak self] in
          guard let self else { return }
          self.failed("无法打开 \(entry.name) 的菜单，已暂停收纳。可直接点击顶部原图标。")
          self.show()
        }
      }
    }
  }

  func openFocus() {
    DispatchQueue.global(qos: .userInitiated).async {
      _ = MenuAccess.openFocus()
    }
  }
}

// Accessibility calls can block. Collect results off the UI thread and publish once.
private final class Batch: @unchecked Sendable {
  private let lock = NSLock()
  private var rows: [Extra] = []
  func add(_ more: [Extra]) {
    lock.lock()
    defer { lock.unlock() }
    rows += more
  }
  func results() -> [Extra] {
    lock.lock()
    defer { lock.unlock() }
    return rows
  }
}
