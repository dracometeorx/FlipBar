import AppKit
import SwiftUI

enum ManagerTab: String, CaseIterable {
  case apps
  case appearance
}

@MainActor final class Store: ObservableObject {
  private let defaults = UserDefaults.standard
  private let lease = FBVisibility()
  private var current: [String]?
  private var revision = 0
  private var pending = false
  private var usedIDs = Set<String>()
  private var timer: Timer?
  private var refreshWork: DispatchWorkItem?
  private var stale = false
  private let scanner = OperationQueue()
  @Published var entries: [Extra] = []
  @Published var layout = Layout(UserDefaults.standard.stringArray(forKey: "order") ?? [])
  @Published var trusted = MenuAccess.trusted()
  @Published var scanning = false
  @Published var conflict: String?
  @Published var message: String?
  @Published var enabled = UserDefaults.standard.bool(forKey: "enabled")
  @Published var scroll = UserDefaults.standard.bool(forKey: "scroll")
  @Published var autoClose = UserDefaults.standard.object(forKey: "autoClose") as? Bool ?? true
  @Published var editing = false
  @Published var managerTab: ManagerTab = .apps
  @Published var hoveredTileID: String?
  @Published var hoveredRowID: String?
  @Published var active = false
  @Published var appearance: AppearanceConfig
  @Published var barMaxWidth: CGFloat = 540
  var close: () -> Void = {}
  var closeImmediate: () -> Void = {}
  var show: () -> Void = {}
  var changeWheel: () -> Void = {}
  var appearanceChanged: () -> Void = {}

  init() {
    let d = UserDefaults.standard
    let style = PanelStyle(rawValue: d.string(forKey: "panelStyle") ?? "") ?? .grid
    let storedCols = d.object(forKey: "gridColumns") as? Int ?? 4
    let iconSize = IconSize(rawValue: d.string(forKey: "iconSize") ?? "") ?? .regular
    let barShowLabels = d.bool(forKey: "barShowLabels")
    let menuBarIcon = MenuBarIcon(rawValue: d.string(forKey: "menuBarIcon") ?? "") ?? .chevron
    let showCountBadge = d.bool(forKey: "showCountBadge")
    let animateTransitions = d.object(forKey: "animateTransitions") as? Bool ?? true
    appearance = AppearanceConfig(
      panelStyle: style,
      gridColumns: AppearanceConfig.clampColumns(storedCols),
      iconSize: iconSize,
      barShowLabels: barShowLabels,
      menuBarIcon: menuBarIcon,
      showCountBadge: showCountBadge,
      animateTransitions: animateTransitions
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
        if self.trusted != MenuAccess.trusted()
          || (self.enabled && self.runningIDs() != self.usedIDs)
        {
          self.refresh()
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
  func refresh() {
    trusted = MenuAccess.trusted()
    conflict = manager()
    if !trusted || conflict != nil {
      if enabled { setEnabled(false) }
      if !trusted {
        entries = []
        return
      }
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
      self.updateVisibility()
      self.appearanceChanged()
    }
  }
  func toggle(_ id: String) {
    layout.toggle(id)
    save()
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
    appearanceChanged()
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
    enabled = value && canEnable
    defaults.set(enabled, forKey: "enabled")
    message = nil
    updateVisibility()
    appearanceChanged()
  }
  func stop() {
    revision += 1
    lease.stop()
    current = nil
    pending = false
    active = false
    appearanceChanged()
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
      trusted: trusted, conflict: conflict != nil, installed: installed)
    guard ids != current else { return }
    stop()
    guard let ids else { return }
    current = ids
    let ticket = revision
    pending = true
    let sent = lease.begin(ids) { [weak self] success in
      guard let self, self.revision == ticket else { return }
      self.pending = false
      if success {
        self.active = true
        self.appearanceChanged()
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
