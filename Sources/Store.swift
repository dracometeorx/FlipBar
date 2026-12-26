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
  private var appIconCache: [String: NSImage] = [:]
  private var appNameCache: [String: String] = [:]

  @Published var entries: [Extra] = []
  @Published var systemEntries: [Extra] = []
  @Published var layout: Layout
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
  @Published var swapAutoReturnSeconds: Int
  @Published var settingsSection: SettingsSection = .general
  @Published var settingsSearchText: String = ""
  @Published var selectedBucket: IconBucket = .page(1)
  @Published var renamingPageIndex: Int?
  @Published var pageNameDraft: String = ""
  @Published var reordering = false
  @Published var reorderMessage: String?
  @Published var hoveredTileID: String?
  @Published var hoveredRowID: String?
  @Published var draggingItemKey: String?
  @Published var draggingSourceBucket: IconBucket?
  @Published var dropTargetBucket: IconBucket?
  @Published var dropTargetKey: String?
  @Published var active = false
  @Published var activePageIndex = 0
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
  var ownStatusItemFrame: () -> CGRect? = { nil }

  var isSwapMode: Bool { appearance.panelStyle == .swap }
  var swapped: Bool { activePageIndex > 0 }
  var shouldHideOwnStatusItem: Bool {
    appearance.hideMenuBarIcon && isSwapMode && scroll && trusted
  }
  var activePageName: String {
    guard layout.pages.indices.contains(activePageIndex) else { return "第 1 页" }
    return layout.pages[activePageIndex].name
  }

  init() {
    let d = UserDefaults.standard
    if let data = d.data(forKey: "layoutV2"),
      let snap = try? JSONDecoder().decode(LayoutSnapshot.self, from: data)
    {
      layout = Layout(snapshot: snap)
    } else {
      layout = Layout(d.stringArray(forKey: "order") ?? [])
    }

    if d.object(forKey: "swapAutoReturnSeconds") != nil {
      swapAutoReturnSeconds = AutoReturnDelay.clamp(d.integer(forKey: "swapAutoReturnSeconds")).rawValue
    } else {
      let legacyAutoClose = d.object(forKey: "autoClose") as? Bool ?? true
      swapAutoReturnSeconds = legacyAutoClose ? AutoReturnDelay.sec5.rawValue : AutoReturnDelay.off.rawValue
    }

    let style = PanelStyle(rawValue: d.string(forKey: "panelStyle") ?? "") ?? .grid
    let storedCols = d.object(forKey: "gridColumns") as? Int ?? 4
    let iconSize = IconSize(rawValue: d.string(forKey: "iconSize") ?? "") ?? .regular
    let barShowLabels = d.bool(forKey: "barShowLabels")
    let menuBarIcon = MenuBarIcon(rawValue: d.string(forKey: "menuBarIcon") ?? "") ?? .chevron
    let showCountBadge = d.bool(forKey: "showCountBadge")
    let animateTransitions = d.object(forKey: "animateTransitions") as? Bool ?? true
    let captureLiveIcons = d.object(forKey: "captureLiveIcons") as? Bool ?? true
    let showFocusProxy = d.object(forKey: "showFocusProxy") as? Bool ?? true
    let hideMenuBarIcon = d.bool(forKey: "hideMenuBarIcon")
    appearance = AppearanceConfig(
      panelStyle: style,
      gridColumns: AppearanceConfig.clampColumns(storedCols),
      iconSize: iconSize,
      barShowLabels: barShowLabels,
      menuBarIcon: menuBarIcon,
      showCountBadge: showCountBadge,
      animateTransitions: animateTransitions,
      captureLiveIcons: captureLiveIcons,
      showFocusProxy: showFocusProxy,
      hideMenuBarIcon: hideMenuBarIcon
    )
  }

  func openSettings(_ section: SettingsSection = .general) {
    settingsSection = section
    close()
    openSettingsWindow(section)
  }

  func appIcon(for bundle: String) -> NSImage? {
    if let cached = appIconCache[bundle] {
      return cached
    }
    var resolved: NSImage?
    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
      let path = url.path
      if let range = path.range(of: ".app/Contents/") {
        let parentPath = String(path[..<range.lowerBound]) + ".app"
        resolved = NSWorkspace.shared.icon(forFile: parentPath)
      } else {
        resolved = NSWorkspace.shared.icon(forFile: path)
      }
    }
    if resolved == nil {
      resolved = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first?.icon
    }
    if let resolved {
      appIconCache[bundle] = resolved
    }
    return resolved
  }

  func appDisplayName(for bundle: String) -> String {
    if let live = entries.first(where: { $0.bundle == bundle })?.name, !live.isEmpty {
      return live
    }
    if let sys = systemEntries.first(where: { $0.bundle == bundle })?.name, !sys.isEmpty {
      return sys
    }
    if let cached = appNameCache[bundle] {
      return cached
    }
    var resolved: String?
    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
      let path = url.path
      let displayURL: URL
      if let range = path.range(of: ".app/Contents/") {
        displayURL = URL(fileURLWithPath: String(path[..<range.lowerBound]) + ".app")
      } else {
        displayURL = url
      }
      var name = FileManager.default.displayName(atPath: displayURL.path)
      if name.hasSuffix(".app") { name.removeLast(4) }
      if !name.isEmpty { resolved = name }
    }
    if resolved == nil {
      resolved = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first?
        .localizedName
    }
    let finalName = resolved ?? bundle
    appNameCache[bundle] = finalName
    return finalName
  }

  func itemCount(for bundle: String) -> Int {
    entries.filter { $0.bundle == bundle }.count
  }

  let installed = Bundle.main.bundleURL.resolvingSymlinksInPath().path.hasPrefix("/Applications/")
  let supported =
    ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 27
    && FBVisibility.checkConfiguration()
  var apps: [NSRunningApplication] { NSWorkspace.shared.runningApplications }
  var chosen: [Extra] {
    layout.order.flatMap { id in entries.filter { $0.bundle == id } }
  }
  var hiddenCount: Int {
    let tucked = Set(layout.pages.dropFirst().flatMap(\.apps)).union(layout.alwaysHidden)
    return entries.filter { tucked.contains($0.bundle) }.count
  }
  var canEnable: Bool {
    installed && supported && trusted && conflict == nil
      && layout.hasAnyHiddenApps(running: runningIDs(), detected: Set(entries.map(\.bundle)))
  }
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
        let tracked = self.layout.allExplicitIDs()
        let trackedNow = nowIDs.intersection(tracked)
        let trackedPrev = self.usedIDs.intersection(tracked)
        if self.trusted != MenuAccess.trusted()
          || (self.enabled && (!nowIDs.isSubset(of: self.usedIDs) || trackedNow != trackedPrev))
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
      if activePageIndex != 0 {
        activePageIndex = 0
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
    let sysBatch = Batch()
    let ownFrame = ownStatusItemFrame()
    for (id, pid, name) in work {
      group.enter()
      scanner.addOperation {
        defer { group.leave() }
        batch.add(MenuAccess.scan(id, pid, name))
      }
    }
    group.enter()
    scanner.addOperation {
      defer { group.leave() }
      sysBatch.add(MenuAccess.scanSystemItems(ownFrame: ownFrame))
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
      let sysResult = sysBatch.results().sorted {
        ($0.frame?.midX ?? 0) < ($1.frame?.midX ?? 0)
      }
      if self.entries != result { self.entries = result }
      if self.systemEntries != sysResult { self.systemEntries = sysResult }
      if !self.recaptureInProgress && !self.reordering {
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
    guard !capturingIcons, !recaptureInProgress, !reordering, trusted else { return }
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

  private func scanEntriesAndSystemNow() async -> (thirdParty: [Extra], system: [Extra]) {
    let work = apps.compactMap { app -> (String, pid_t, String)? in
      guard let id = app.bundleIdentifier, Layout.eligible(id), !app.isTerminated else {
        return nil
      }
      return (id, app.processIdentifier, app.localizedName ?? id)
    }
    let ownFrame = ownStatusItemFrame()
    return await withCheckedContinuation { continuation in
      let group = DispatchGroup()
      let batch = Batch()
      let sysBatch = Batch()
      for (id, pid, name) in work {
        group.enter()
        scanner.addOperation {
          defer { group.leave() }
          batch.add(MenuAccess.scan(id, pid, name))
        }
      }
      group.enter()
      scanner.addOperation {
        defer { group.leave() }
        sysBatch.add(MenuAccess.scanSystemItems(ownFrame: ownFrame))
      }
      group.notify(queue: .main) {
        let sorted = batch.results().sorted {
          if $0.bundle == $1.bundle { return ($0.pid, $0.index) < ($1.pid, $1.index) }
          return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        let sysSorted = sysBatch.results().sorted {
          ($0.frame?.midX ?? 0) < ($1.frame?.midX ?? 0)
        }
        continuation.resume(returning: (sorted, sysSorted))
      }
    }
  }

  private func scanEntriesNow() async -> [Extra] {
    await scanEntriesAndSystemNow().thirdParty
  }

  // MARK: - Bucket & Page Management

  private func save() {
    if let data = try? JSONEncoder().encode(layout.snapshot) {
      defaults.set(data, forKey: "layoutV2")
    }
    defaults.set(layout.order, forKey: "order")
  }

  func assign(_ id: String, to bucket: IconBucket) {
    layout.assign(id, to: bucket)
    save()
    stickyAllowed.remove(id)
    if !layout.hasAnyHiddenApps(running: runningIDs(), detected: Set(entries.map(\.bundle))) {
      if enabled { setEnabled(false) }
    } else {
      updateVisibility()
    }
    appearanceChanged()
  }

  func toggle(_ id: String) {
    layout.toggle(id)
    save()
    stickyAllowed.subtract(layout.order)
    if !layout.hasAnyHiddenApps(running: runningIDs(), detected: Set(entries.map(\.bundle))) {
      if enabled { setEnabled(false) }
    } else {
      updateVisibility()
    }
    appearanceChanged()
  }

  func move(_ id: String, in bucket: IconBucket, by delta: Int) {
    layout.move(id, in: bucket, by: delta)
    save()
  }

  func move(_ id: String, _ delta: Int) {
    layout.move(id, delta)
    save()
  }

  var liveDescriptors: [ItemDescriptor] {
    entries.map(\.descriptor) + systemEntries.map(\.descriptor)
  }

  func subItems(for bundle: String) -> [Extra] {
    entries.filter { $0.bundle == bundle }
  }

  func resolvedItems(for bucket: IconBucket) -> [ItemDescriptor] {
    let descriptors = liveDescriptors
    var liveByKey: [String: ItemDescriptor] = [:]
    for d in descriptors {
      liveByKey[d.key] = d
    }
    return layout.resolvedItemOrder(for: bucket, liveItems: descriptors).map { key in
      if let live = liveByKey[key] {
        return live
      }
      let bundle = ItemKey.bundle(from: key)
      let appName = appDisplayName(for: bundle)
      return ItemDescriptor(
        key: key,
        bundle: bundle,
        name: appName,
        subLabel: ItemKey.fallbackSubLabel(from: key),
        frame: nil,
        isSystem: SystemItemInfo.isSystemOrOwn(bundle: bundle),
        symbolName: nil
      )
    }
  }

  func moveItem(_ key: String, in bucket: IconBucket, by delta: Int) {
    layout.moveItem(key, in: bucket, liveItems: liveDescriptors, by: delta)
    save()
  }

  func stripItems(for bucket: IconBucket) -> [ItemDescriptor] {
    var list = resolvedItems(for: bucket)
    if bucket == .page(0) {
      let existingKeys = Set(list.map(\.key))
      let explicit = layout.allExplicitIDs()
      for desc in entries.map(\.descriptor)
      where !explicit.contains(desc.bundle) && !existingKeys.contains(desc.key) {
        if let newFrame = desc.frame,
          let insertIdx = list.firstIndex(where: { existing in
            guard let ef = existing.frame else { return false }
            return ef.midX > newFrame.midX
          })
        {
          list.insert(desc, at: insertIdx)
        } else if let firstPinnedIdx = list.firstIndex(where: { layout.isPinnedKey($0.key) }) {
          list.insert(desc, at: firstPinnedIdx)
        } else {
          list.append(desc)
        }
      }
    }
    return list
  }

  func isRunning(bundle: String) -> Bool {
    if SystemItemInfo.isSystemOrOwn(bundle: bundle) {
      return true
    }
    return apps.contains { $0.bundleIdentifier == bundle && !$0.isTerminated }
  }

  func beginDrag(_ itemKey: String, from bucket: IconBucket) {
    draggingItemKey = itemKey
    draggingSourceBucket = bucket
  }

  func canDrop(into targetBucket: IconBucket) -> Bool {
    guard let draggedKey = draggingItemKey else { return false }
    if SystemItemInfo.isSystemOrOwn(key: draggedKey) {
      let allowedInPinned =
        targetBucket == .alwaysVisible
        && (draggingSourceBucket == nil || draggingSourceBucket == .alwaysVisible)
      let allowedInPage: Bool = {
        if case .page = targetBucket { return draggingSourceBucket == targetBucket }
        return false
      }()
      return allowedInPinned || allowedInPage
    }
    let bundle = ItemKey.bundle(from: draggedKey)
    if layout.alwaysVisible.contains(bundle) {
      if draggingSourceBucket == targetBucket { return true }
      if case .page = draggingSourceBucket, targetBucket != .alwaysHidden { return false }
      return true
    }
    return true
  }

  func updateDropTarget(bucket: IconBucket?, beforeKey: String?) {
    if dropTargetBucket != bucket || dropTargetKey != beforeKey {
      dropTargetBucket = bucket
      dropTargetKey = beforeKey
    }
  }

  func clearDropTarget(ifMatching bucket: IconBucket, key: String?) {
    if dropTargetBucket == bucket && dropTargetKey == key {
      dropTargetBucket = nil
      dropTargetKey = nil
    }
  }

  func endDrag() {
    draggingItemKey = nil
    draggingSourceBucket = nil
    dropTargetBucket = nil
    dropTargetKey = nil
  }

  @discardableResult
  func performDrop(into bucket: IconBucket, before targetKey: String?) -> Bool {
    guard let draggedKey = draggingItemKey else { return false }
    layout.dropItem(
      draggedKey,
      from: draggingSourceBucket,
      into: bucket,
      before: targetKey,
      liveItems: liveDescriptors
    )
    save()
    endDrag()
    if !layout.hasAnyHiddenApps(running: runningIDs(), detected: Set(entries.map(\.bundle))) {
      if enabled { setEnabled(false) }
    } else {
      updateVisibility()
    }
    appearanceChanged()
    return true
  }

  func syncOrderFromMenuBar(for bucket: IconBucket) {
    let items = stripItems(for: bucket)
    let mergedKeys = layout.mergeVisibleAndOfflineKeys(items: items, for: bucket)
    if bucket == .page(0) {
      for item in items
      where !item.isSystem && !SystemItemInfo.isSystemOrOwn(bundle: item.bundle)
        && !layout.isExplicitlyAssigned(item.bundle)
      {
        layout.assign(item.bundle, to: .page(0))
      }
    }
    layout.setItemOrder(mergedKeys, for: bucket)
    save()
    reorderMessage = "已读取当前菜单栏的从左到右顺序。"
  }

  func syncCurrentMenuBarOrder() {
    guard trusted, !reordering else { return }
    reordering = true
    reorderMessage = "正在读取全部页面当前菜单栏顺序…"

    Task { @MainActor [weak self] in
      guard let self else { return }
      defer {
        self.reordering = false
        self.swapStateChanged()
        self.appearanceChanged()
      }

      if self.enabled && self.canEnable {
        let originalPage = self.activePageIndex
        let running = self.runningIDs()
        var pagesToVisit: [Int] = [originalPage]
        for idx in self.layout.pages.indices where idx != originalPage {
          if idx == 0 || !Set(self.layout.pages[idx].apps).intersection(running).isEmpty {
            pagesToVisit.append(idx)
          }
        }

        var syncedPages = 0
        for idx in pagesToVisit {
          if self.activePageIndex != idx {
            self.activePageIndex = idx
            self.updateVisibility()
            self.swapStateChanged()
            try? await Task.sleep(nanoseconds: 420_000_000)
          }
          let fresh = await self.scanEntriesAndSystemNow()
          if !fresh.thirdParty.isEmpty { self.entries = fresh.thirdParty }
          if !fresh.system.isEmpty { self.systemEntries = fresh.system }
          if syncedPages == 0 {
            self.syncOrderFromMenuBar(for: .alwaysVisible)
          }
          self.syncOrderFromMenuBar(for: .page(idx))
          syncedPages += 1
        }

        if self.activePageIndex != originalPage {
          self.activePageIndex = originalPage
          self.updateVisibility()
          self.swapStateChanged()
          try? await Task.sleep(nanoseconds: 350_000_000)
          let restored = await self.scanEntriesAndSystemNow()
          if !restored.thirdParty.isEmpty { self.entries = restored.thirdParty }
          if !restored.system.isEmpty { self.systemEntries = restored.system }
        }
        self.reorderMessage = "已读取全部 \(syncedPages) 个页面的当前菜单栏顺序。"
      } else {
        let fresh = await self.scanEntriesAndSystemNow()
        if !fresh.thirdParty.isEmpty { self.entries = fresh.thirdParty }
        if !fresh.system.isEmpty { self.systemEntries = fresh.system }
        self.syncOrderFromMenuBar(for: .alwaysVisible)
        for idx in self.layout.pages.indices {
          self.syncOrderFromMenuBar(for: .page(idx))
        }
        self.reorderMessage = "已读取全部 \(self.layout.pages.count) 个页面的当前菜单栏顺序。"
      }
    }
  }

  func addPage() {
    let idx = layout.addPage()
    save()
    selectedBucket = .page(idx)
    renamingPageIndex = idx
    pageNameDraft = layout.pages[idx].name
    appearanceChanged()
  }

  func removePage(at index: Int) {
    guard layout.pages.count > 2, layout.pages.indices.contains(index) else { return }
    layout.removePage(at: index)
    save()
    if renamingPageIndex == index {
      renamingPageIndex = nil
    }
    if activePageIndex >= layout.pages.count || activePageIndex == index {
      activePageIndex = 0
      swapStateChanged()
    }
    if case .page(let sel) = selectedBucket {
      if sel == index {
        selectedBucket = .page(0)
      } else if sel > index {
        selectedBucket = .page(sel - 1)
      }
    }
    updateVisibility()
    appearanceChanged()
  }

  func renamePage(at index: Int, to name: String) {
    layout.renamePage(at: index, to: name)
    save()
    renamingPageIndex = nil
    pageNameDraft = ""
    appearanceChanged()
  }

  func setActivePage(_ index: Int) {
    guard layout.pages.indices.contains(index) else { return }
    if index > 0 {
      guard enabled && canEnable && isSwapMode else { return }
    }
    guard activePageIndex != index else { return }
    activePageIndex = index
    updateVisibility()
    appearanceChanged()
    focusChanged()
    swapStateChanged()
  }

  @discardableResult
  func stepPage(by delta: Int) -> Bool {
    guard enabled && canEnable && isSwapMode else { return false }
    let next = layout.stepActivePageIndex(
      from: activePageIndex, by: delta, running: runningIDs(), detected: Set(entries.map(\.bundle)))
    guard next != activePageIndex else { return false }
    setActivePage(next)
    return true
  }

  func navigablePagePosition() -> (index: Int, count: Int) {
    var indices = layout.navigablePageIndices(
      running: runningIDs(), detected: Set(entries.map(\.bundle)))
    if !indices.contains(activePageIndex) {
      indices.append(activePageIndex)
      indices.sort()
    }
    let pos = indices.firstIndex(of: activePageIndex) ?? 0
    return (pos, max(1, indices.count))
  }

  func cycleNextPage() {
    guard enabled && canEnable && isSwapMode else { return }
    let next = layout.nextActivePageIndex(
      from: activePageIndex, running: runningIDs(), detected: Set(entries.map(\.bundle)))
    setActivePage(next)
  }

  func setSwapped(_ value: Bool) {
    setActivePage(value ? 1 : 0)
  }

  func toggleSwap() {
    cycleNextPage()
  }

  // MARK: - Appearance & Mode

  func setPanelStyle(_ style: PanelStyle) {
    appearance.panelStyle = style
    defaults.set(style.rawValue, forKey: "panelStyle")
    if style != .swap && activePageIndex != 0 {
      activePageIndex = 0
      updateVisibility()
      swapStateChanged()
    }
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
    appearanceChanged()
  }

  func setClose(_ value: Bool) {
    autoClose = value
    defaults.set(value, forKey: "autoClose")
  }

  func setSwapAutoReturnSeconds(_ seconds: Int) {
    let clamped = AutoReturnDelay.clamp(seconds).rawValue
    swapAutoReturnSeconds = clamped
    defaults.set(clamped, forKey: "swapAutoReturnSeconds")
    swapStateChanged()
  }

  func setHideMenuBarIcon(_ value: Bool) {
    appearance.hideMenuBarIcon = value
    defaults.set(value, forKey: "hideMenuBarIcon")
    if value && !scroll {
      setScroll(true)
    }
    appearanceChanged()
  }

  // MARK: - Hiding Assertion

  func setEnabled(_ value: Bool) {
    if value { conflict = manager() }
    let shouldEnable = value && canEnable
    if shouldEnable && !active && appearance.captureLiveIcons && screenCaptureGranted
      && !isSwapMode && !recaptureInProgress && !capturingIcons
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
    if !enabled && activePageIndex != 0 {
      activePageIndex = 0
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
    activePageIndex = 0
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
      pageIndex: activePageIndex)
    guard let ids else {
      if activePageIndex > 0 && enabled && canEnable {
        releaseLease()
      } else {
        stop()
      }
      return
    }
    guard ids != current else { return }
    if activePageIndex == 0 {
      stickyAllowed.formUnion(ids)
      stickyAllowed.subtract(layout.pages.dropFirst().flatMap(\.apps))
      stickyAllowed.subtract(layout.alwaysHidden)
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

  // MARK: - Per-page Menu Bar Ordering (CGEvent Command-drag)

  func applyMenuBarOrder(forPage pageIndex: Int) {
    guard trusted, enabled, canEnable, !reordering, layout.pages.indices.contains(pageIndex) else {
      return
    }
    let pageName = layout.pages[pageIndex].name
    reordering = true
    reorderMessage = "正在应用「\(pageName)」排序…"
    let savedCursor = MenuBarReorderer.currentCursorLocation()

    Task { @MainActor [weak self] in
      guard let self else { return }
      defer {
        MenuBarReorderer.restoreCursor(savedCursor)
        self.reordering = false
        self.swapStateChanged()
        self.appearanceChanged()
      }

      if self.activePageIndex != pageIndex {
        self.activePageIndex = pageIndex
        self.updateVisibility()
        self.swapStateChanged()
        try? await Task.sleep(nanoseconds: 420_000_000)
      } else {
        try? await Task.sleep(nanoseconds: 150_000_000)
      }

      let safeX = MenuBarReorderer.safeMinX()
      let initialScan = await self.scanEntriesAndSystemNow()
      if !initialScan.thirdParty.isEmpty { self.entries = initialScan.thirdParty }
      if !initialScan.system.isEmpty { self.systemEntries = initialScan.system }
      let initialAll = initialScan.thirdParty + initialScan.system
      let desired = self.layout.desiredItemOrder(
        forPage: pageIndex, liveItems: initialAll.map(\.descriptor))
      let maxSteps = max(6, desired.count * 2)
      var movesDone = 0
      var stuck = false
      var lastFromX: CGFloat?
      var lastKey: String?

      for step in 0..<maxSteps {
        let currentScan = step == 0 ? initialScan : await self.scanEntriesAndSystemNow()
        if !currentScan.thirdParty.isEmpty { self.entries = currentScan.thirdParty }
        if !currentScan.system.isEmpty { self.systemEntries = currentScan.system }
        let allEntries = currentScan.thirdParty + currentScan.system
        let liveDesired = self.layout.desiredItemOrder(
          forPage: pageIndex, liveItems: allEntries.map(\.descriptor))
        let visible = allEntries.compactMap { entry -> VisibleBarItem? in
          guard let frame = entry.frame else { return nil }
          return VisibleBarItem(key: entry.itemKey, bundle: entry.bundle, frame: frame)
        }
        guard
          let move = MenuBarReorderPlanner.nextMove(
            visibleItems: visible, desiredOrder: liveDesired, safeMinX: safeX)
        else {
          break
        }
        if let prevX = lastFromX, lastKey == move.key, abs(move.from.x - prevX) < 4 {
          stuck = true
          break
        }
        lastFromX = move.from.x
        lastKey = move.key
        await MenuBarReorderer.performCommandDrag(from: move.from, to: move.to)
        movesDone += 1
      }

      if stuck {
        self.reorderMessage = "「\(pageName)」已移动 \(movesDone) 次，部分图标未响应拖动（可手动 ⌘ + 拖动微调）。"
      } else if movesDone == 0 {
        self.reorderMessage = "「\(pageName)」当前菜单栏顺序已与设置一致。"
      } else {
        self.reorderMessage = "「\(pageName)」排序已应用（移动 \(movesDone) 次）。"
      }
      self.refresh()
    }
  }

  // MARK: - Actions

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
