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
  private var lastScannedRunningIDs = Set<String>()
  private var knownBundles = Set<String>()
  private var timer: Timer?
  private var focusTimer: Timer?
  private var refreshWork: DispatchWorkItem?
  private var pendingDiscoveryWork: DispatchWorkItem?
  private var pendingDiscoveryRetries: [String: Int] = [:]
  private var stale = false
  private var scanningFocus = false
  private let scanner = OperationQueue()
  private var appIconCache: [String: NSImage] = [:]
  private var appNameCache: [String: String] = [:]

  @Published var entries: [Extra] = []
  @Published var systemEntries: [Extra] = []
  @Published var layout: Layout
  @Published var trusted = MenuAccess.trusted()
  @Published var screenCaptureGranted = MenuBarSlideTransition.screenCaptureGranted()
  @Published var focusInfo: FocusInfo = .inactive
  @Published var fullDiskAccessGranted: Bool = false
  @Published var focusTier: FocusDetectionTier = .unauthorized
  var focusDetectionTier: String { focusTier.localizedTitle }
  @Published var scanning = false
  @Published var conflict: String?
  @Published var message: String?
  @Published var enabled = UserDefaults.standard.bool(forKey: "enabled")
  @Published var scroll = UserDefaults.standard.object(forKey: "scroll") as? Bool ?? true
  @Published var invertScroll = UserDefaults.standard.bool(forKey: "invertScroll")
  @Published var swapAutoReturnSeconds: Int
  @Published var newAppPolicy: NewAppPolicy =
    NewAppPolicy(rawValue: UserDefaults.standard.string(forKey: "newAppPolicy") ?? "")
    ?? .keepOnPage1
  @Published var loginItemStatus: LoginItemStatus = LoginItemManager.currentStatus()
  var launchAtLogin: Bool {
    loginItemStatus == .enabled || loginItemStatus == .requiresApproval
  }
  @Published var settingsSection: SettingsSection = .general
  @Published var settingsSearchText: String = ""
  @Published var selectedBucket: IconBucket = .page(1)
  @Published var renamingPageIndex: Int?
  @Published var pageNameDraft: String = ""
  @Published var reordering = false
  @Published var reorderMessage: String?
  @Published var hoveredRowID: String?
  @Published var draggingItemKey: String?
  @Published var draggingSourceBucket: IconBucket?
  @Published var dropTargetBucket: IconBucket?
  @Published var dropTargetKey: String?
  @Published var active = false
  @Published var activePageIndex = 0
  @Published var appearance: AppearanceConfig
  @Published var hudPlacements: [String: DisplayHUDPlacement]
  @Published var language: AppLanguage
  @Published var isRepositioningHUD = false

  var changeWheel: () -> Void = {}
  var appearanceChanged: () -> Void = {}
  var focusChanged: () -> Void = {}
  var swapStateChanged: () -> Void = {}
  var languageChanged: () -> Void = {}
  var hudAppearanceChanged: () -> Void = {}
  var batteryWidgetChanged: () -> Void = {}
  var openSettingsWindow: (SettingsSection) -> Void = { _ in }
  var ownStatusItemFrame: () -> CGRect? = { nil }
  var batteryWidgetStatusItemFrame: () -> CGRect? = { nil }
  var cancelActiveTransition: () -> Void = {}
  var previewHUDAction: () -> Void = {}
  var setRepositionHUDAction: (Bool) -> Void = { _ in }
  var openPermissionGuideAction: (PermissionGuideKind) -> Void = { _ in }
  var dismissPermissionGuideAction: () -> Void = {}

  var swapped: Bool { activePageIndex > 0 }
  var shouldHideOwnStatusItem: Bool {
    guard trusted && scroll else { return false }
    switch layout.ownIconPlacement {
    case .alwaysVisible: return false
    case .alwaysHidden: return true
    case .page(let id):
      guard enabled && canEnable, layout.pages.indices.contains(activePageIndex) else { return false }
      return layout.pages[activePageIndex].id != id
    }
  }
  var shouldHideBatteryWidget: Bool {
    guard appearance.showBatteryWidget else { return true }
    switch layout.batteryWidgetPlacement {
    case .alwaysVisible: return false
    case .alwaysHidden: return true
    case .page(let id):
      guard enabled && canEnable, layout.pages.indices.contains(activePageIndex) else { return false }
      return layout.pages[activePageIndex].id != id
    }
  }
  var activePageName: String {
    guard layout.pages.indices.contains(activePageIndex) else { return L10n.tr("page.numbered", 1) }
    return layout.pages[activePageIndex].localizedDisplayName
  }

  init() {
    let d = UserDefaults.standard
    let savedLang = AppLanguage(rawValue: d.string(forKey: "appLanguage") ?? "") ?? .system
    language = savedLang
    L10n.current = L10n.resolve(savedLang)
    let snapshot = d.data(forKey: "layoutV2").flatMap {
      try? JSONDecoder().decode(LayoutSnapshot.self, from: $0)
    }
    var initialLayout = snapshot.map(Layout.init(snapshot:))
      ?? Layout(d.stringArray(forKey: "order") ?? [])
    let migrateHidden = d.bool(forKey: "hideMenuBarIcon")
      && (snapshot?.ownIconPlacement ?? .alwaysVisible) == .alwaysVisible
      && !d.bool(forKey: "ownIconPlacementMigrated")
    if migrateHidden { initialLayout.setOwnIconPlacement(.alwaysHidden) }
    layout = initialLayout

    if d.object(forKey: "swapAutoReturnSeconds") != nil {
      swapAutoReturnSeconds = AutoReturnDelay.clamp(d.integer(forKey: "swapAutoReturnSeconds")).rawValue
    } else {
      let legacyAutoClose = d.object(forKey: "autoClose") as? Bool ?? true
      swapAutoReturnSeconds = legacyAutoClose ? AutoReturnDelay.sec5.rawValue : AutoReturnDelay.off.rawValue
    }

    let menuBarIcon = MenuBarIcon(rawValue: d.string(forKey: "menuBarIcon") ?? "") ?? .chevron
    let showCountBadge = d.bool(forKey: "showCountBadge")
    let animateTransitions = d.object(forKey: "animateTransitions") as? Bool ?? true
    let showFocusProxy = d.object(forKey: "showFocusProxy") as? Bool ?? true
    let hideMenuBarIcon = initialLayout.ownIconPlacement == .alwaysHidden
    let hudTheme = HUDTheme(rawValue: d.string(forKey: "hudTheme") ?? "") ?? .system
    let hudTintIntensity =
      d.object(forKey: "hudTintIntensity") != nil
      ? HUDStyleMath.clampedTint(d.double(forKey: "hudTintIntensity")) : 0.25
    let hudTintColor = HUDTintColor(rawValue: d.string(forKey: "hudTintColor") ?? "") ?? .accent
    let hudIndicatorStyle =
      HUDIndicatorStyle(rawValue: d.string(forKey: "hudIndicatorStyle") ?? "") ?? .dotsAndTitle
    let hapticFeedback = d.object(forKey: "hapticFeedback") as? Bool ?? true
    let dockGlowEnabled = d.object(forKey: "dockGlowEnabled") as? Bool ?? true
    let dockGlowColor = HUDTintColor(rawValue: d.string(forKey: "dockGlowColor") ?? "") ?? .violet
    let showBatteryWidget = d.object(forKey: "showBatteryWidget") as? Bool ?? true
    let batteryColorStatus = d.object(forKey: "batteryColorStatus") as? Bool ?? true
    hudPlacements =
      d.data(forKey: "hudDisplayPlacementsV1").flatMap {
        try? JSONDecoder().decode([String: DisplayHUDPlacement].self, from: $0)
      } ?? [:]
    appearance = AppearanceConfig(
      menuBarIcon: menuBarIcon,
      showCountBadge: showCountBadge,
      animateTransitions: animateTransitions,
      showFocusProxy: showFocusProxy,
      hideMenuBarIcon: hideMenuBarIcon,
      hudTheme: hudTheme,
      hudTintIntensity: hudTintIntensity,
      hudTintColor: hudTintColor,
      hudIndicatorStyle: hudIndicatorStyle,
      hapticFeedback: hapticFeedback,
      dockGlowEnabled: dockGlowEnabled,
      dockGlowColor: dockGlowColor,
      showBatteryWidget: showBatteryWidget,
      batteryColorStatus: batteryColorStatus
    )
    if migrateHidden { save() }
    d.set(hideMenuBarIcon, forKey: "hideMenuBarIcon")
    d.set(true, forKey: "ownIconPlacementMigrated")
    knownBundles = Set(d.stringArray(forKey: "knownMenuBarBundles") ?? [])
      .union(initialLayout.allExplicitIDs())
  }

  func openSettings(_ section: SettingsSection = .general) {
    settingsSection = section
    openSettingsWindow(section)
  }

  private func enclosingAppPath(_ path: String) -> String? {
    guard let range = path.range(of: ".app/Contents/") else { return nil }
    return String(path[..<range.lowerBound]) + ".app"
  }

  private func displayName(at path: String) -> String? {
    var name = FileManager.default.displayName(atPath: path)
    if name.hasSuffix(".app") { name.removeLast(4) }
    return name.isEmpty ? nil : name
  }

  func appIcon(for bundle: String) -> NSImage? {
    if let cached = appIconCache[bundle] {
      return cached
    }
    var resolved: NSImage?
    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) {
      let path = url.path
      resolved = NSWorkspace.shared.icon(forFile: enclosingAppPath(path) ?? path)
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
      resolved = displayName(at: enclosingAppPath(path) ?? path)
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
  var hiddenCount: Int {
    let tucked = Set(layout.pages.dropFirst().flatMap(\.apps)).union(layout.alwaysHidden)
    let detectedTucked = entries.filter { tucked.contains($0.bundle) }
    let runningTucked = runningIDs().intersection(tucked)
    return max(detectedTucked.count, runningTucked.count)
  }
  var canEnable: Bool {
    installed && supported && trusted && conflict == nil
      && layout.hasAnyHiddenApps(running: runningIDs(), detected: Set(entries.map(\.bundle)))
  }
  var caution: String? {
    if let conflict { return L10n.tr("store.caution.conflict", conflict) }
    if !installed { return L10n.tr("store.caution.notInstalled") }
    if !supported { return L10n.tr("store.caution.unsupported") }
    return nil
  }

  func start() {
    scanner.maxConcurrentOperationCount = 4
    scanner.qualityOfService = .utility
    let center = NSWorkspace.shared.notificationCenter
    center.addObserver(
      self,
      selector: #selector(applicationDidLaunch(_:)),
      name: NSWorkspace.didLaunchApplicationNotification,
      object: nil
    )
    for event in [
      NSWorkspace.didTerminateApplicationNotification,
      NSWorkspace.didWakeNotification,
    ] {
      center.addObserver(self, selector: #selector(changed), name: event, object: nil)
    }
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(appDidBecomeActive),
      name: NSApplication.didBecomeActiveNotification,
      object: nil
    )
    timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
      Task { @MainActor in
        guard let self else { return }
        let scGranted = MenuBarSlideTransition.screenCaptureGranted()
        if self.screenCaptureGranted != scGranted {
          self.screenCaptureGranted = scGranted
        }
        let nowIDs = self.runningIDs()
        let baselineIDs = self.scanning ? self.lastScannedRunningIDs : self.usedIDs
        let tracked = self.layout.allExplicitIDs()
        let trackedNow = nowIDs.intersection(tracked)
        let trackedPrev = baselineIDs.intersection(tracked)
        if self.trusted != MenuAccess.trusted()
          || (self.enabled && (!nowIDs.isSubset(of: baselineIDs) || trackedNow != trackedPrev))
        {
          self.refresh()
        }
      }
    }
    focusTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
      Task { @MainActor in
        guard let self else { return }
        if self.appearance.showFocusProxy {
          self.refreshFocus()
        }
      }
    }
    refreshLoginItemStatus()
    refresh()
  }

  @objc private func appDidBecomeActive() {
    refreshLoginItemStatus()
    refreshFocus()
  }

  @objc private func applicationDidLaunch(_ notification: Notification) {
    if let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
      let id = app.bundleIdentifier,
      Layout.isAutoManagedNewApp(id),
      !knownBundles.contains(id),
      !layout.isExplicitlyAssigned(id)
    {
      pendingDiscoveryRetries[id] = 3
    }
    changed()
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

  func applyFocusProbeResult(_ result: FocusProbeResult) {
    if fullDiskAccessGranted != result.fullDiskAccessGranted {
      fullDiskAccessGranted = result.fullDiskAccessGranted
    }
    if focusTier != result.activeTier {
      focusTier = result.activeTier
    }
    if focusInfo != result.info {
      focusInfo = result.info
      focusChanged()
    }
  }

  func refreshFocus() {
    guard !scanningFocus else { return }
    scanningFocus = true
    DispatchQueue.global(qos: .utility).async { [weak self] in
      let result = FocusDetector.probe()
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.scanningFocus = false
        self.applyFocusProbeResult(result)
      }
    }
  }

  func openFullDiskAccessSettings() {
    FocusDetector.openFullDiskAccessSettings()
  }

  private func scanTargets() -> [(String, pid_t, String)] {
    apps.compactMap { app in
      guard let id = app.bundleIdentifier, Layout.eligible(id), !app.isTerminated else {
        return nil
      }
      let parentName = app.bundleURL.flatMap { enclosingAppPath($0.path) }.flatMap { displayName(at: $0) }
      return (id, app.processIdentifier, parentName ?? app.localizedName ?? id)
    }
  }

  func refresh() {
    trusted = MenuAccess.trusted()
    screenCaptureGranted = MenuBarSlideTransition.screenCaptureGranted()
    refreshLoginItemStatus()
    conflict = manager()
    if !trusted || conflict != nil {
      cancelActiveTransition()
      if activePageIndex != 0 {
        activePageIndex = 0
        swapStateChanged()
      }
      if enabled { setEnabled(false, persist: false) }
      if !trusted {
        entries = []
        systemEntries = []
        if focusInfo != .inactive {
          focusInfo = .inactive
          focusChanged()
        }
        appearanceChanged()
        return
      }
      appearanceChanged()
    } else if !enabled && message == nil && defaults.bool(forKey: "enabled") && canEnable {
      enabled = true
    }
    if appearance.showFocusProxy {
      refreshFocus()
    }
    if scanning {
      stale = true
      return
    }
    scanning = true
    lastScannedRunningIDs = runningIDs()
    let work = scanTargets()
    let group = DispatchGroup()
    let batch = Batch()
    let sysBatch = Batch()
    let ownFrame = ownStatusItemFrame()
    let batteryFrame = appearance.showBatteryWidget ? batteryWidgetStatusItemFrame() : nil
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
      sysBatch.add(MenuAccess.scanSystemItems(ownFrame: ownFrame, batteryFrame: batteryFrame))
    }
    group.notify(queue: .main) { [weak self] in
      guard let self else { return }
      self.scanning = false
      guard MenuAccess.trusted() else {
        self.stale = false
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
      let discoveredBundles = result.map(\.bundle)
      if !self.defaults.bool(forKey: "knownMenuBarBundlesSeeded") {
        let seeded = self.layout.allExplicitIDs().union(
          discoveredBundles.filter { Layout.isAutoManagedNewApp($0) })
        self.knownBundles.formUnion(seeded)
        self.saveKnownBundles()
        self.defaults.set(true, forKey: "knownMenuBarBundlesSeeded")
      } else {
        let previousKnownCount = self.knownBundles.count
        let newlyAssigned = self.layout.ingestDiscoveredBundles(
          discoveredBundles,
          knownBundles: &self.knownBundles,
          policy: self.newAppPolicy
        )
        if self.knownBundles.count != previousKnownCount {
          self.saveKnownBundles()
        }
        if !newlyAssigned.isEmpty {
          self.save()
        }
      }
      let discoveredSet = Set(discoveredBundles)
      let liveRunning = self.runningIDs()
      self.pendingDiscoveryRetries = self.pendingDiscoveryRetries.filter { id, _ in
        !discoveredSet.contains(id)
          && !self.knownBundles.contains(id)
          && !self.layout.isExplicitlyAssigned(id)
          && liveRunning.contains(id)
      }
      if !self.pendingDiscoveryRetries.isEmpty {
        var nextRetries: [String: Int] = [:]
        for (id, remaining) in self.pendingDiscoveryRetries where remaining > 1 {
          nextRetries[id] = remaining - 1
        }
        self.pendingDiscoveryRetries = nextRetries
        self.pendingDiscoveryWork?.cancel()
        let retry = DispatchWorkItem { [weak self] in
          self?.refresh()
        }
        self.pendingDiscoveryWork = retry
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0, execute: retry)
      } else {
        self.pendingDiscoveryWork?.cancel()
        self.pendingDiscoveryWork = nil
      }
      if !self.reordering {
        self.updateVisibility()
      }
      self.appearanceChanged()
      if self.stale {
        self.stale = false
        self.refresh()
      }
    }
  }

  private func scanEntriesAndSystemNow() async -> (thirdParty: [Extra], system: [Extra]) {
    let work = scanTargets()
    let ownFrame = ownStatusItemFrame()
    let batteryFrame = appearance.showBatteryWidget ? batteryWidgetStatusItemFrame() : nil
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
        sysBatch.add(MenuAccess.scanSystemItems(ownFrame: ownFrame, batteryFrame: batteryFrame))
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

  // MARK: - Bucket & Page Management

  private func save() {
    if let data = try? JSONEncoder().encode(layout.snapshot) {
      defaults.set(data, forKey: "layoutV2")
    }
    defaults.set(layout.order, forKey: "order")
  }

  private func saveKnownBundles() {
    defaults.set(Array(knownBundles).sorted(), forKey: "knownMenuBarBundles")
  }

  private func recordKnownBundle(_ id: String) {
    guard Layout.isAutoManagedNewApp(id) else { return }
    if knownBundles.insert(id).inserted {
      saveKnownBundles()
    }
  }

  func setNewAppPolicy(_ policy: NewAppPolicy) {
    newAppPolicy = policy
    defaults.set(policy.rawValue, forKey: "newAppPolicy")
  }

  func setLanguage(_ newLanguage: AppLanguage) {
    guard language != newLanguage else { return }
    language = newLanguage
    defaults.set(newLanguage.rawValue, forKey: "appLanguage")
    L10n.current = L10n.resolve(newLanguage)
    languageChanged()
    appearanceChanged()
    focusChanged()
    hudAppearanceChanged()
    objectWillChange.send()
    if trusted && !reordering {
      refresh()
    }
  }

  func refreshLoginItemStatus() {
    let updated = LoginItemManager.currentStatus()
    if loginItemStatus != updated {
      loginItemStatus = updated
    }
  }

  func setLaunchAtLogin(_ enabled: Bool) {
    let result = LoginItemManager.setEnabled(enabled)
    loginItemStatus = result.status
    if let err = result.errorMessage {
      message = L10n.tr("store.error.loginItem", err)
    } else if message?.hasPrefix(L10n.tr("store.error.loginItemPrefix")) == true {
      message = nil
    }
  }

  func openLoginItemsSettings() {
    LoginItemManager.openLoginItemsSettings()
  }

  func assign(_ id: String, to bucket: IconBucket) {
    if id == Layout.own {
      setOwnIconPlacement(layout.ownIconPlacement(for: bucket))
      return
    }
    if id == Layout.batteryWidget {
      setBatteryWidgetPlacement(layout.ownIconPlacement(for: bucket))
      return
    }
    recordKnownBundle(id)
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
    recordKnownBundle(id)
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
    // Page changes can hide or restore our status items between scans.
    let own = ItemDescriptor(
      key: Layout.own, bundle: Layout.own, name: "FlipBar", subLabel: "",
      frame: ownStatusItemFrame(), isSystem: true)
    let system = systemEntries
      .filter { $0.bundle != Layout.own && $0.bundle != Layout.batteryWidget }
      .map(\.descriptor)
    var extras: [ItemDescriptor] = [own]
    if appearance.showBatteryWidget {
      extras.append(
        ItemDescriptor(
          key: Layout.batteryWidget,
          bundle: Layout.batteryWidget,
          name: L10n.tr("battery.layout.name"),
          subLabel: "",
          frame: batteryWidgetStatusItemFrame(),
          isSystem: true,
          symbolName: "battery.100"
        )
      )
    }
    return entries.map(\.descriptor) + system + extras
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
    return layout.resolvedItemOrder(for: bucket, liveItems: descriptors)
      .filter { appearance.showBatteryWidget || $0 != Layout.batteryWidget }
      .map { key in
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
    return layout.canDrop(draggedKey, from: draggingSourceBucket, into: targetBucket)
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
    guard let draggedKey = draggingItemKey, canDrop(into: bucket) else { return false }
    layout.dropItem(
      draggedKey,
      from: draggingSourceBucket,
      into: bucket,
      before: targetKey,
      liveItems: liveDescriptors
    )
    endDrag()
    if draggedKey == Layout.own {
      saveOwnIconPlacement()
      return true
    }
    if draggedKey == Layout.batteryWidget {
      saveBatteryWidgetPlacement()
      return true
    }
    recordKnownBundle(ItemKey.bundle(from: draggedKey))
    save()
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
    reorderMessage = L10n.tr("store.reorder.readCurrent")
  }

  func syncCurrentMenuBarOrder() {
    guard trusted, !reordering else { return }
    reordering = true
    reorderMessage = L10n.tr("store.reorder.readingAll")

    Task { @MainActor [weak self] in
      guard let self else { return }
      defer {
        self.reordering = false
        self.swapStateChanged()
        self.appearanceChanged()
      }

      if self.enabled && self.canEnable {
        let originalPage = self.activePageIndex
        let navigable = self.layout.navigablePageIndices(
          running: self.runningIDs(), detected: Set(self.entries.map(\.bundle)))
        let pagesToVisit = [originalPage] + navigable.filter { $0 != originalPage }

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
        self.reorderMessage = L10n.tr("store.reorder.readAllDone", syncedPages)
      } else {
        let fresh = await self.scanEntriesAndSystemNow()
        if !fresh.thirdParty.isEmpty { self.entries = fresh.thirdParty }
        if !fresh.system.isEmpty { self.systemEntries = fresh.system }
        self.syncOrderFromMenuBar(for: .alwaysVisible)
        for idx in self.layout.pages.indices {
          self.syncOrderFromMenuBar(for: .page(idx))
        }
        self.reorderMessage = L10n.tr("store.reorder.readAllDone", self.layout.pages.count)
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
    if activePageIndex >= index {
      cancelActiveTransition()
      activePageIndex = activePageIndex == index ? 0 : activePageIndex - 1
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

  func setActivePage(
    _ index: Int,
    fromTransition: Bool = false,
    onSettled: (() -> Void)? = nil
  ) {
    guard layout.pages.indices.contains(index) else {
      onSettled?()
      return
    }
    if index > 0 {
      guard enabled && canEnable else {
        onSettled?()
        return
      }
    }
    guard activePageIndex != index else {
      onSettled?()
      return
    }
    if !fromTransition {
      cancelActiveTransition()
    }
    activePageIndex = index
    updateVisibility(onSettled: onSettled)
    appearanceChanged()
    focusChanged()
    swapStateChanged()
  }

  @discardableResult
  func stepPage(
    by delta: Int,
    fromTransition: Bool = false,
    onSettled: (() -> Void)? = nil
  ) -> Bool {
    guard enabled && canEnable else {
      onSettled?()
      return false
    }
    let next = layout.stepActivePageIndex(
      from: activePageIndex, by: delta, running: runningIDs(), detected: Set(entries.map(\.bundle)))
    guard next != activePageIndex else {
      onSettled?()
      return false
    }
    setActivePage(next, fromTransition: fromTransition, onSettled: onSettled)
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

  func cycleNextPage(fromTransition: Bool = false, onSettled: (() -> Void)? = nil) {
    guard enabled && canEnable else {
      onSettled?()
      return
    }
    let next = layout.nextActivePageIndex(
      from: activePageIndex, running: runningIDs(), detected: Set(entries.map(\.bundle)))
    setActivePage(next, fromTransition: fromTransition, onSettled: onSettled)
  }

  func setSwapped(_ value: Bool) {
    setActivePage(value ? 1 : 0)
  }

  func toggleSwap(fromTransition: Bool = false, onSettled: (() -> Void)? = nil) {
    cycleNextPage(fromTransition: fromTransition, onSettled: onSettled)
  }

  // MARK: - Appearance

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

  func setShowFocusProxy(_ value: Bool) {
    appearance.showFocusProxy = value
    defaults.set(value, forKey: "showFocusProxy")
    if value && trusted {
      refreshFocus()
    }
    focusChanged()
  }

  func setHUDTheme(_ theme: HUDTheme) {
    appearance.hudTheme = theme
    defaults.set(theme.rawValue, forKey: "hudTheme")
    hudAppearanceChanged()
  }

  func setHUDTintIntensity(_ value: Double) {
    let clamped = HUDStyleMath.clampedTint(value)
    appearance.hudTintIntensity = clamped
    defaults.set(clamped, forKey: "hudTintIntensity")
    hudAppearanceChanged()
  }

  func setHUDTintColor(_ color: HUDTintColor) {
    appearance.hudTintColor = color
    defaults.set(color.rawValue, forKey: "hudTintColor")
    hudAppearanceChanged()
  }

  func setHUDIndicatorStyle(_ style: HUDIndicatorStyle) {
    appearance.hudIndicatorStyle = style
    defaults.set(style.rawValue, forKey: "hudIndicatorStyle")
    hudAppearanceChanged()
  }

  func setHapticFeedback(_ value: Bool) {
    appearance.hapticFeedback = value
    defaults.set(value, forKey: "hapticFeedback")
    hudAppearanceChanged()
  }

  func setDockGlowEnabled(_ value: Bool) {
    appearance.dockGlowEnabled = value
    defaults.set(value, forKey: "dockGlowEnabled")
    hudAppearanceChanged()
  }

  func setDockGlowColor(_ color: HUDTintColor) {
    appearance.dockGlowColor = color
    defaults.set(color.rawValue, forKey: "dockGlowColor")
    hudAppearanceChanged()
  }

  func setShowBatteryWidget(_ value: Bool) {
    appearance.showBatteryWidget = value
    defaults.set(value, forKey: "showBatteryWidget")
    if value && layout.batteryWidgetPlacement == .alwaysHidden {
      layout.setBatteryWidgetPlacement(.alwaysVisible)
      save()
    }
    batteryWidgetChanged()
    appearanceChanged()
    if trusted && !reordering {
      refresh()
    }
  }

  func setBatteryColorStatus(_ value: Bool) {
    appearance.batteryColorStatus = value
    defaults.set(value, forKey: "batteryColorStatus")
    batteryWidgetChanged()
  }

  func previewHUD() {
    if isRepositioningHUD {
      setRepositioningHUD(false)
    }
    previewHUDAction()
  }

  private func saveHUDPlacements() {
    if let data = try? JSONEncoder().encode(hudPlacements) {
      defaults.set(data, forKey: "hudDisplayPlacementsV1")
    }
  }

  func saveHUDPlacement(_ placement: DisplayHUDPlacement, for displayKey: String) {
    hudPlacements[displayKey] = placement
    saveHUDPlacements()
  }

  func resetHUDPlacement(for displayKey: String) {
    hudPlacements.removeValue(forKey: displayKey)
    saveHUDPlacements()
    if isRepositioningHUD {
      setRepositionHUDAction(true)
    }
  }

  func resetAllHUDPlacements() {
    hudPlacements.removeAll()
    saveHUDPlacements()
    if isRepositioningHUD {
      setRepositionHUDAction(true)
    }
  }

  func setRepositioningHUD(_ enabled: Bool) {
    if isRepositioningHUD != enabled {
      isRepositioningHUD = enabled
    }
    setRepositionHUDAction(enabled)
  }

  func setScroll(_ value: Bool) {
    scroll = value
    defaults.set(value, forKey: "scroll")
    changeWheel()
    appearanceChanged()
  }

  func setInvertScroll(_ value: Bool) {
    invertScroll = value
    defaults.set(value, forKey: "invertScroll")
  }

  func setSwapAutoReturnSeconds(_ seconds: Int) {
    let clamped = AutoReturnDelay.clamp(seconds).rawValue
    swapAutoReturnSeconds = clamped
    defaults.set(clamped, forKey: "swapAutoReturnSeconds")
    swapStateChanged()
  }

  func setOwnIconPlacement(_ placement: OwnIconPlacement) {
    layout.setOwnIconPlacement(placement)
    saveOwnIconPlacement()
  }

  private func saveOwnIconPlacement() {
    appearance.hideMenuBarIcon = layout.ownIconPlacement == .alwaysHidden
    defaults.set(appearance.hideMenuBarIcon, forKey: "hideMenuBarIcon")
    save()
    if layout.ownIconPlacement != .alwaysVisible && !scroll {
      setScroll(true)
    }
    if enabled { updateVisibility() }
    appearanceChanged()
  }

  func setBatteryWidgetPlacement(_ placement: OwnIconPlacement) {
    layout.setBatteryWidgetPlacement(placement)
    saveBatteryWidgetPlacement()
  }

  private func saveBatteryWidgetPlacement() {
    save()
    if enabled { updateVisibility() }
    batteryWidgetChanged()
    appearanceChanged()
  }

  // MARK: - Hiding Assertion

  func setEnabled(_ value: Bool, persist: Bool = true) {
    if value { conflict = manager() }
    let shouldEnable = value && canEnable
    enabled = shouldEnable
    if persist {
      defaults.set(enabled, forKey: "enabled")
    }
    if !enabled {
      cancelActiveTransition()
      if activePageIndex != 0 {
        activePageIndex = 0
        swapStateChanged()
      }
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
    pendingDiscoveryWork?.cancel()
    pendingDiscoveryWork = nil
    pendingDiscoveryRetries.removeAll()
    cancelActiveTransition()
    activePageIndex = 0
    releaseLease()
    swapStateChanged()
  }

  private func failed(_ note: String) {
    setEnabled(false, persist: false)
    message = note
  }

  private func updateVisibility(onSettled: (() -> Void)? = nil) {
    usedIDs = runningIDs()
    let normalizedPage = layout.normalizedActivePageIndex(
      activePageIndex, running: usedIDs, detected: Set(entries.map(\.bundle)))
    if activePageIndex != normalizedPage {
      activePageIndex = normalizedPage
      cancelActiveTransition()
      swapStateChanged()
    }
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
      onSettled?()
      return
    }
    guard ids != current else {
      onSettled?()
      return
    }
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
      guard let self else {
        onSettled?()
        return
      }
      if self.revision != ticket {
        onSettled?()
        return
      }
      self.pending = false
      if success {
        self.active = true
        self.appearanceChanged()
        self.focusChanged()
      } else {
        self.failed(L10n.tr("store.error.rejected"))
      }
      onSettled?()
    }
    if !sent {
      failed(L10n.tr("store.error.unavailable"))
      onSettled?()
      return
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
      guard let self, self.pending, self.revision == ticket else { return }
      self.failed(L10n.tr("store.error.timeout"))
    }
  }

  // MARK: - Per-page Menu Bar Ordering (CGEvent Command-drag)

  func applyMenuBarOrder(forPage pageIndex: Int) {
    guard trusted, enabled, canEnable, !reordering, layout.pages.indices.contains(pageIndex) else {
      return
    }
    let pageName = layout.pages[pageIndex].localizedDisplayName
    reordering = true
    reorderMessage = L10n.tr("store.reorder.applying", pageName)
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
        self.reorderMessage = L10n.tr("store.reorder.stuck", pageName, movesDone)
      } else if movesDone == 0 {
        self.reorderMessage = L10n.tr("store.reorder.unchanged", pageName)
      } else {
        self.reorderMessage = L10n.tr("store.reorder.done", pageName, movesDone)
      }
      self.refresh()
    }
  }

  // MARK: - Actions

  func openFocus() {
    DispatchQueue.global(qos: .userInitiated).async {
      _ = MenuAccess.openFocus()
    }
  }

  func openControlCenter() {
    DispatchQueue.global(qos: .userInitiated).async {
      if !MenuAccess.openControlCenter() {
        _ = MenuAccess.openFocusSettings()
      }
    }
  }

  var nextUngrantedPermissionKind: PermissionGuideKind {
    if !trusted { return .accessibility }
    if !screenCaptureGranted { return .screenRecording }
    if !fullDiskAccessGranted { return .fullDiskAccess }
    return .accessibility
  }

  func openPermissionGuide(_ kind: PermissionGuideKind) {
    openPermissionGuideAction(kind)
  }

  func dismissPermissionGuide() {
    dismissPermissionGuideAction()
  }

  func openFocusSettings() {
    _ = MenuAccess.openFocusSettings()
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
