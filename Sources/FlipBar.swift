import AppKit
import SwiftUI

@main @MainActor final class FlipBar: NSObject, NSApplicationDelegate {
  let store = Store()
  private lazy var settingsWindow = SettingsWindowController(store: store)
  private let pageHUD = PageFlipHUD()
  private let barTransition = MenuBarSlideTransition()
  private let permissionGuide = PermissionGuideController()
  private let batteryWidget = BatteryWidgetController()
  private var item: NSStatusItem!
  private var focusItem: NSStatusItem?
  private var wheel = WheelGate()
  private var globalScroll: Any?
  private var localScroll: Any?
  private var swapIdle: Timer?
  private var autoReturnTracker = AutoReturnTracker()
  private var swapMonitor: Any?

  static func main() {
    let app = NSApplication.shared
    let delegate = FlipBar()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    installMainMenu()
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.autosaveName = "FlipBar"
    if let button = item.button {
      button.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "FlipBar")
      button.toolTip = L10n.tr("status.tooltip.default")
      button.target = self
      button.action = #selector(clicked)
      button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }
    store.changeWheel = { [weak self] in self?.installScroll() }
    store.appearanceChanged = { [weak self] in self?.updateStatusButton() }
    store.focusChanged = { [weak self] in self?.updateFocusStatusItem() }
    store.swapStateChanged = { [weak self] in self?.syncSwapMonitor() }
    store.languageChanged = { [weak self] in
      guard let self else { return }
      self.installMainMenu()
      self.settingsWindow.refreshTitle()
      self.updateStatusButton()
      self.updateFocusStatusItem()
      self.batteryWidget.update(store: self.store)
    }
    store.batteryWidgetChanged = { [weak self] in
      guard let self else { return }
      self.batteryWidget.update(store: self.store)
    }
    batteryWidget.onPopoverClosed = { [weak self] in
      self?.installScroll()
    }
    store.hudAppearanceChanged = { [weak self] in
      guard let self else { return }
      if self.store.isRepositioningHUD {
        self.pageHUD.updateRepositionAppearance(self.store.appearance)
      } else if self.settingsWindow.window?.isVisible == true {
        let pos = self.store.navigablePagePosition()
        let targetScreen =
          self.settingsWindow.window?.screen
          ?? self.item.button?.window?.screen
          ?? NSScreen.main
        self.pageHUD.previewAppearanceChange(
          pageIndex: pos.index,
          pageCount: pos.count,
          pageName: self.store.activePageName,
          appearance: self.store.appearance,
          screen: targetScreen,
          placements: self.store.hudPlacements
        )
      }
    }
    pageHUD.onExitRepositionMode = { [weak self] in
      guard let self else { return }
      if self.store.isRepositioningHUD {
        self.store.isRepositioningHUD = false
      }
    }
    store.openSettingsWindow = { [weak self] section in self?.showSettings(section) }
    store.ownStatusItemFrame = { [weak self] in self?.ownStatusItemQuartzFrame() }
    store.batteryWidgetStatusItemFrame = { [weak self] in
      self?.batteryWidget.statusItemQuartzFrame()
    }
    store.cancelActiveTransition = { [weak self] in self?.barTransition.hideImmediate() }
    store.previewHUDAction = { [weak self] in
      guard let self else { return }
      let pos = self.store.navigablePagePosition()
      let targetScreen =
        self.settingsWindow.window?.screen
        ?? self.item.button?.window?.screen
        ?? NSScreen.main
      Haptics.pageFlip(enabled: self.store.appearance.hapticFeedback)
      self.pageHUD.show(
        pageIndex: pos.index,
        pageCount: pos.count,
        pageName: self.store.activePageName,
        animate: self.store.appearance.animateTransitions,
        appearance: self.store.appearance,
        screen: targetScreen,
        placements: self.store.hudPlacements,
        duration: 1.8
      )
    }
    store.setRepositionHUDAction = { [weak self] enabled in
      guard let self else { return }
      if enabled {
        let pos = self.store.navigablePagePosition()
        let targetScreen =
          self.settingsWindow.window?.screen
          ?? self.item.button?.window?.screen
          ?? NSScreen.main
        self.pageHUD.enterRepositionMode(
          pageIndex: pos.index,
          pageCount: pos.count,
          pageName: self.store.activePageName,
          appearance: self.store.appearance,
          screen: targetScreen,
          placements: self.store.hudPlacements,
          onSavePlacement: { [weak self] key, placement in
            self?.store.saveHUDPlacement(placement, for: key)
          }
        )
      } else {
        self.pageHUD.exitRepositionMode()
      }
    }
    store.openPermissionGuideAction = { [weak self] kind in
      guard let self else { return }
      self.permissionGuide.show(kind: kind, store: self.store, openSettings: true)
    }
    store.dismissPermissionGuideAction = { [weak self] in
      self?.permissionGuide.hide()
    }
    store.start()
    updateStatusButton()
    updateFocusStatusItem()
    batteryWidget.update(store: store)
    installScroll()
    if !store.trusted || !store.layout.hasConfiguredHiddenApps {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
        self?.showSettings(self?.store.trusted == true ? .icons : .permissions)
      }
    }
  }

  private func installMainMenu() {
    let mainMenu = NSMenu()

    let appMenuItem = NSMenuItem()
    let appMenu = NSMenu()
    let prefsItem = appMenu.addItem(
      withTitle: L10n.tr("menu.settings"), action: #selector(openGeneralSettings), keyEquivalent: ",")
    prefsItem.target = self
    appMenu.addItem(.separator())
    let quitItem = appMenu.addItem(
      withTitle: L10n.tr("menu.quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    quitItem.target = NSApp
    appMenuItem.submenu = appMenu
    mainMenu.addItem(appMenuItem)

    let editMenuItem = NSMenuItem()
    let editMenu = NSMenu(title: L10n.tr("menu.edit"))
    editMenu.addItem(withTitle: L10n.tr("menu.undo"), action: Selector(("undo:")), keyEquivalent: "z")
    editMenu.addItem(.separator())
    editMenu.addItem(withTitle: L10n.tr("menu.cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    editMenu.addItem(withTitle: L10n.tr("menu.copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    editMenu.addItem(withTitle: L10n.tr("menu.paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    editMenu.addItem(withTitle: L10n.tr("menu.selectAll"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    editMenuItem.submenu = editMenu
    mainMenu.addItem(editMenuItem)

    let windowMenuItem = NSMenuItem()
    let windowMenu = NSMenu(title: L10n.tr("menu.window"))
    windowMenu.addItem(
      withTitle: L10n.tr("menu.closeWindow"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    windowMenuItem.submenu = windowMenu
    mainMenu.addItem(windowMenuItem)

    NSApp.mainMenu = mainMenu
  }

  private static func primaryScreenHeight() -> CGFloat? {
    (NSScreen.screens.first(where: { $0.frame.origin == .zero }) ?? NSScreen.screens.first)?
      .frame.height
  }

  private func ownStatusItemQuartzFrame() -> CGRect? {
    guard item?.isVisible != false,
      let rect = item?.button?.window?.frame,
      let primaryHeight = Self.primaryScreenHeight()
    else { return nil }
    return CGRect(
      x: rect.minX,
      y: primaryHeight - rect.maxY,
      width: rect.width,
      height: rect.height
    )
  }

  private func showSettings(_ section: SettingsSection) {
    if store.swapped && !store.reordering { store.setActivePage(0) }
    settingsWindow.show(section: section)
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if store.shouldHideOwnStatusItem {
      showSettings(.icons)
      return false
    }
    if store.swapped { store.setSwapped(false) }
    store.setEnabled(false)
    showSettings(.icons)
    return false
  }

  @objc private func clicked() {
    if NSApp.currentEvent?.type == .rightMouseUp
      || NSApp.currentEvent?.modifierFlags.contains(.control) == true
    {
      let menu = NSMenu()
      if store.enabled {
        for (index, page) in store.layout.pages.enumerated() {
          let pageItem = menu.addItem(
            withTitle: page.localizedDisplayName, action: #selector(jumpToPage(_:)), keyEquivalent: "")
          pageItem.target = self
          pageItem.tag = index
          pageItem.state = store.activePageIndex == index ? .on : .off
        }
        menu.addItem(.separator())
      }
      let settingsItem = menu.addItem(
        withTitle: L10n.tr("status.menu.openSettings"), action: #selector(openGeneralSettings), keyEquivalent: ",")
      settingsItem.target = self
      let manageItem = menu.addItem(
        withTitle: L10n.tr("status.menu.layout"), action: #selector(manage), keyEquivalent: "")
      manageItem.target = self
      let appearanceItem = menu.addItem(
        withTitle: L10n.tr("status.menu.appearance"), action: #selector(openAppearance), keyEquivalent: "")
      appearanceItem.target = self
      menu.addItem(.separator())
      if store.enabled {
        let restoreItem = menu.addItem(
          withTitle: L10n.tr("status.menu.showAll"), action: #selector(restore), keyEquivalent: "")
        restoreItem.target = self
      } else {
        let enableItem = menu.addItem(
          withTitle: L10n.tr("status.menu.enable"), action: #selector(enableHiding), keyEquivalent: "")
        enableItem.target = self
        enableItem.isEnabled = store.canEnable
      }
      let quitItem = menu.addItem(
        withTitle: L10n.tr("menu.quit"), action: #selector(quit), keyEquivalent: "q")
      quitItem.target = self
      if let button = item.button {
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 4), in: button)
      }
    } else if store.enabled && store.canEnable {
      let nextIdx = store.layout.nextActivePageIndex(
        from: store.activePageIndex,
        running: Set(store.apps.compactMap(\.bundleIdentifier)),
        detected: Set(store.entries.map(\.bundle))
      )
      transitionToPage(nextIdx, on: item.button?.window?.screen, direction: 1, showHUD: true)
    } else if store.swapped {
      store.setActivePage(0)
    } else {
      showSettings(store.trusted ? .icons : .permissions)
    }
  }

  private func makeStationaryRightXResolver(
    toPage nextPage: Int,
    on screen: NSScreen?
  ) -> (@Sendable () async -> CGFloat?)? {
    let layout = store.layout
    let fromPage = store.activePageIndex
    let baseItems = store.liveDescriptors
    let stationaryKeys = layout.trailingStationaryPinnedKeys(
      fromPage: fromPage,
      toPage: nextPage,
      liveItems: baseItems
    )
    guard !stationaryKeys.isEmpty else { return nil }

    var relevantBundles = Set(stationaryKeys.map { ItemKey.bundle(from: $0) })
    relevantBundles.formUnion(layout.changingBundles(fromPage: fromPage, toPage: nextPage))
    let ownFrame = ownStatusItemQuartzFrame()
    let batteryFrame = batteryWidget.statusItemQuartzFrame()

    let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first
    let targetQuartzRect: CGRect? = {
      guard let targetScreen, let primaryHeight = Self.primaryScreenHeight() else { return nil }
      let f = targetScreen.frame
      return CGRect(
        x: f.minX,
        y: primaryHeight - f.maxY,
        width: f.width,
        height: f.height
      )
    }()

    let capturedBundles = relevantBundles
    return { @Sendable () async -> CGFloat? in
      let freshFrames: [String: CGRect]? = await withCheckedContinuation { continuation in
        final class OnceFlag: @unchecked Sendable {
          private let lock = NSLock()
          private var done = false
          func claim() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if done { return false }
            done = true
            return true
          }
        }
        let once = OnceFlag()
        DispatchQueue.global(qos: .userInitiated).async {
          let frames = MenuAccess.liveFramesByItemKey(
            forBundles: capturedBundles,
            ownFrame: ownFrame,
            batteryFrame: batteryFrame
          )
          if once.claim() {
            continuation.resume(returning: frames)
          }
        }
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.25) {
          if once.claim() {
            continuation.resume(returning: nil)
          }
        }
      }

      func frameOnTargetScreen(_ frame: CGRect?) -> CGRect? {
        guard let frame else { return nil }
        guard let rect = targetQuartzRect else { return frame }
        let inX = frame.midX >= rect.minX - 4 && frame.midX <= rect.maxX + 4
        let inY = frame.minY >= rect.minY - 8 && frame.minY <= rect.minY + 60
        return (inX && inY) ? frame : nil
      }

      let resolvedItems: [ItemDescriptor] = baseItems.map { item in
        let rawFrame: CGRect?
        if let freshFrames, capturedBundles.contains(item.bundle) {
          rawFrame = freshFrames[item.key]
        } else {
          rawFrame = item.frame
        }
        return ItemDescriptor(
          key: item.key,
          bundle: item.bundle,
          name: item.name,
          subLabel: item.subLabel,
          frame: frameOnTargetScreen(rawFrame),
          isSystem: item.isSystem,
          symbolName: item.symbolName
        )
      }
      return layout.changingRightEdgeX(
        fromPage: fromPage,
        toPage: nextPage,
        liveItems: resolvedItems
      )
    }
  }

  private func pageCacheDescriptor(forPage pageIndex: Int) -> PageStripCacheDescriptor? {
    guard store.layout.pages.indices.contains(pageIndex) else { return nil }
    let running = Set(store.apps.compactMap(\.bundleIdentifier))
    let detected = Set(store.entries.map(\.bundle))
    let pageID = store.layout.pages[pageIndex].id
    let canRestrict = store.enabled && store.canEnable

    let ownHidden: Bool
    if store.trusted && store.scroll {
      switch store.layout.ownIconPlacement {
      case .alwaysVisible: ownHidden = false
      case .alwaysHidden: ownHidden = true
      case .page(let id): ownHidden = canRestrict && pageID != id
      }
    } else {
      ownHidden = false
    }

    let batteryHidden: Bool
    if store.appearance.showBatteryWidget {
      switch store.layout.batteryWidgetPlacement {
      case .alwaysVisible: batteryHidden = false
      case .alwaysHidden: batteryHidden = true
      case .page(let id): batteryHidden = canRestrict && pageID != id
      }
    } else {
      batteryHidden = true
    }

    let focusVisible = store.active && store.appearance.showFocusProxy && store.focusInfo.isActive
    let iconStyleToken =
      "\(store.appearance.menuBarIcon.rawValue):\(store.appearance.showCountBadge ? 1 : 0):\(store.appearance.batteryColorStatus ? 1 : 0)"
    let signature = store.layout.pageVisualSignature(
      forPage: pageIndex,
      running: running,
      detected: detected,
      detectedItemKeys: store.entries.map(\.itemKey),
      ownIconVisible: !ownHidden,
      batteryWidgetVisible: !batteryHidden,
      focusProxyVisible: focusVisible,
      iconStyleToken: iconStyleToken
    )
    return PageStripCacheDescriptor(pageID: pageID, signature: signature)
  }

  private func transitionToPage(
    _ targetIndex: Int,
    on screen: NSScreen?,
    direction: Int,
    showHUD: Bool,
    shouldCommit: (@MainActor () -> Bool)? = nil,
    onAbort: (@MainActor () -> Void)? = nil
  ) {
    let fromDesc = pageCacheDescriptor(forPage: store.activePageIndex)
    let targetDesc = pageCacheDescriptor(forPage: targetIndex)
    barTransition.run(
      screen: screen,
      direction: direction,
      fromPage: fromDesc,
      targetPage: targetDesc,
      resolveStationaryRightX: makeStationaryRightXResolver(toPage: targetIndex, on: screen),
      animate: store.appearance.animateTransitions,
      shouldCommit: shouldCommit,
      onAbort: onAbort,
      performSwap: { [weak self] onSettled in
        guard let self else { onSettled(); return false }
        let prev = self.store.activePageIndex
        self.store.setActivePage(targetIndex, fromTransition: true, onSettled: onSettled)
        return self.store.activePageIndex != prev
      },
      onDissolveStart: { [weak self] in
        guard let self, showHUD else { return }
        Haptics.pageFlip(enabled: self.store.appearance.hapticFeedback)
        let pos = self.store.navigablePagePosition()
        self.pageHUD.show(
          pageIndex: pos.index,
          pageCount: pos.count,
          pageName: self.store.activePageName,
          animate: self.store.appearance.animateTransitions,
          appearance: self.store.appearance,
          screen: screen,
          placements: self.store.hudPlacements
        )
      }
    )
  }

  @objc private func jumpToPage(_ sender: NSMenuItem) {
    let targetIndex = sender.tag
    let screen = item.button?.window?.screen
    let direction = targetIndex >= store.activePageIndex ? 1 : -1
    transitionToPage(targetIndex, on: screen, direction: direction, showHUD: true)
  }
  @objc private func openGeneralSettings() { showSettings(.general) }
  @objc private func manage() { showSettings(.icons) }
  @objc private func openAppearance() { showSettings(.appearance) }
  @objc private func focusClicked() {
    if NSApp.currentEvent?.type == .rightMouseUp
      || NSApp.currentEvent?.modifierFlags.contains(.control) == true
    {
      let menu = NSMenu()
      let titleItem = NSMenuItem(
        title: L10n.tr("focus.menu.current", store.focusInfo.displayLabel), action: nil, keyEquivalent: "")
      titleItem.isEnabled = false
      menu.addItem(titleItem)
      menu.addItem(.separator())

      let ccItem = menu.addItem(
        withTitle: L10n.tr("focus.menu.openCC"), action: #selector(openControlCenterFromFocus), keyEquivalent: "")
      ccItem.target = self

      let settingsItem = menu.addItem(
        withTitle: L10n.tr("focus.menu.openSettings"), action: #selector(openFocusSettingsFromFocus), keyEquivalent: "")
      settingsItem.target = self

      let refreshItem = menu.addItem(
        withTitle: L10n.tr("focus.menu.refresh"), action: #selector(refreshFocusFromMenu), keyEquivalent: "")
      refreshItem.target = self

      menu.addItem(.separator())
      let flipBarItem = menu.addItem(
        withTitle: L10n.tr("focus.menu.openFlipBarSettings"), action: #selector(openFlipBarSettingsFromFocus), keyEquivalent: "")
      flipBarItem.target = self

      if let button = focusItem?.button {
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 4), in: button)
      }
      return
    }
    store.openFocus()
  }
  @objc private func openControlCenterFromFocus() { store.openControlCenter() }
  @objc private func openFocusSettingsFromFocus() { store.openFocusSettings() }
  @objc private func refreshFocusFromMenu() { store.refreshFocus() }
  @objc private func openFlipBarSettingsFromFocus() { showSettings(.permissions) }
  @objc private func enableHiding() { store.setEnabled(true) }
  @objc private func restore() { store.setEnabled(false) }
  @objc private func quit() { NSApp.terminate(nil) }

  private func updateFocusStatusItem() {
    let shouldShow = store.active && store.appearance.showFocusProxy && store.focusInfo.isActive
    if shouldShow {
      let target: NSStatusItem
      if let existing = focusItem {
        target = existing
      } else {
        target = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        target.autosaveName = "FlipBarFocusProxy"
        focusItem = target
      }
      if let button = target.button {
        button.image = FocusSymbolRenderer.image(
          for: store.focusInfo, pointSize: 13.5, weight: .medium)
        button.title = ""
        button.imagePosition = .imageOnly
        button.toolTip = L10n.tr("focus.proxy.tooltip", store.focusInfo.displayLabel)
        button.target = self
        button.action = #selector(focusClicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
      }
    } else if let existing = focusItem {
      NSStatusBar.system.removeStatusItem(existing)
      focusItem = nil
    }
  }

  private func updateStatusButton() {
    guard let item else { return }
    let hideIcon = store.shouldHideOwnStatusItem
    item.isVisible = !hideIcon
    if hideIcon {
      updateFocusStatusItem()
      batteryWidget.update(store: store)
      return
    }
    guard let button = item.button else { return }
    let isOpen = store.swapped
    let isActive = store.active || store.swapped
    let count = store.hiddenCount
    let symbolName = store.appearance.menuBarIcon.symbolName(isOpen: isOpen, isActive: isActive)
    let config = NSImage.SymbolConfiguration(
      pointSize: 13.5, weight: isActive ? .semibold : .regular)
    let image =
      NSImage(systemSymbolName: symbolName, accessibilityDescription: "FlipBar")?
      .withSymbolConfiguration(config)
      ?? NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "FlipBar")
    image?.isTemplate = true
    let title = store.appearance.statusItemTitle(
      active: isActive, hiddenCount: count, activePageIndex: store.activePageIndex,
      pageCount: store.layout.pages.count)
    item.length = title.isEmpty ? NSStatusItem.squareLength : NSStatusItem.variableLength
    button.image = image
    button.title = title
    button.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
    button.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
    button.toolTip = store.appearance.statusItemTooltip(
      enabled: store.enabled, active: isActive, hiddenCount: count,
      activePageIndex: store.activePageIndex, activePageName: store.activePageName)
    updateFocusStatusItem()
    batteryWidget.update(store: store)
  }

  private func isPointInMenuBar(_ loc: NSPoint) -> Bool {
    guard let screen = NSScreen.screens.first(where: { screen in
      let f = screen.frame
      return loc.x >= f.minX && loc.x <= f.maxX && loc.y >= f.minY && loc.y <= f.maxY
    }) else {
      return false
    }
    let band = max(screen.safeAreaInsets.top, NSStatusBar.system.thickness) + 6
    return loc.y >= screen.frame.maxY - band && loc.y <= screen.frame.maxY
  }

  private func syncSwapMonitor() {
    swapIdle?.invalidate()
    swapIdle = nil
    if let swapMonitor {
      NSEvent.removeMonitor(swapMonitor)
      self.swapMonitor = nil
    }
    if store.swapped && !store.reordering && store.swapAutoReturnSeconds > 0 {
      autoReturnTracker.reset(
        inMenuBar: isPointInMenuBar(NSEvent.mouseLocation),
        now: ProcessInfo.processInfo.systemUptime
      )
      swapIdle = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
        Task { @MainActor in
          guard let self, self.store.swapped, !self.store.reordering,
            self.store.swapAutoReturnSeconds > 0
          else {
            return
          }
          let inBar = self.isPointInMenuBar(NSEvent.mouseLocation)
          let now = ProcessInfo.processInfo.systemUptime
          if self.autoReturnTracker.shouldTrigger(
            inMenuBar: inBar,
            now: now,
            delay: TimeInterval(self.store.swapAutoReturnSeconds)
          ) {
            self.swapIdle?.invalidate()
            self.swapIdle = nil
            self.transitionToPage(
              0,
              on: self.item.button?.window?.screen ?? NSScreen.main,
              direction: -1,
              showHUD: false,
              shouldCommit: { [weak self] in
                guard let self else { return false }
                return !self.isPointInMenuBar(NSEvent.mouseLocation)
                  && self.store.swapped
                  && !self.store.reordering
              },
              onAbort: { [weak self] in
                guard let self else { return }
                self.autoReturnTracker.cancelInFlight(
                  inMenuBar: self.isPointInMenuBar(NSEvent.mouseLocation),
                  now: ProcessInfo.processInfo.systemUptime
                )
                self.syncSwapMonitor()
              }
            )
          }
        }
      }
      swapMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown]) {
        [weak self] _ in
        guard let self else { return }
        self.autoReturnTracker.updatePointer(
          inMenuBar: self.isPointInMenuBar(NSEvent.mouseLocation),
          now: ProcessInfo.processInfo.systemUptime
        )
      }
    }
    updateStatusButton()
  }

  private func installScroll() {
    if let globalScroll {
      NSEvent.removeMonitor(globalScroll)
      self.globalScroll = nil
    }
    if let localScroll {
      NSEvent.removeMonitor(localScroll)
      self.localScroll = nil
    }
    guard store.scroll else { return }
    globalScroll = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] in
      self?.onWheel($0)
    }
    localScroll = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] in
      self?.onWheel($0)
      return $0
    }
  }

  private func onWheel(_ event: NSEvent) {
    guard store.enabled && (store.canEnable || store.swapped) else { return }
    let loc = NSEvent.mouseLocation
    guard let screen = NSScreen.screens.first(where: { screen in
      let f = screen.frame
      let height = max(screen.safeAreaInsets.top, NSStatusBar.system.thickness)
      return loc.x >= f.midX && loc.x <= f.maxX
        && loc.y >= f.maxY - height && loc.y <= f.maxY
    }) else { return }
    let dy = Double(event.scrollingDeltaY)
    guard abs(dy) >= 0.8 else { return }
    let direction = WheelGate.pageDirection(
      scrollingDeltaY: dy,
      isDirectionInvertedFromDevice: event.isDirectionInvertedFromDevice,
      invertScroll: store.invertScroll
    )
    let target: Int
    if !store.canEnable && store.swapped {
      target = 0
    } else {
      target = store.layout.cycledActivePageIndex(
        from: store.activePageIndex,
        by: direction,
        running: Set(store.apps.compactMap(\.bundleIdentifier)),
        detected: Set(store.entries.map(\.bundle))
      )
    }
    guard target != store.activePageIndex else { return }
    if wheel.accept(
      time: event.timestamp, delta: dy, onBar: true,
      momentum: !event.momentumPhase.isEmpty)
    {
      transitionToPage(target, on: screen, direction: direction, showHUD: true)
    }
  }

  func applicationWillTerminate(_ notification: Notification) {
    permissionGuide.hideImmediate()
    barTransition.hideImmediate()
    pageHUD.hideImmediate()
    batteryWidget.stop()
    swapIdle?.invalidate()
    swapIdle = nil
    if let swapMonitor {
      NSEvent.removeMonitor(swapMonitor)
      self.swapMonitor = nil
    }
    if let focusItem {
      NSStatusBar.system.removeStatusItem(focusItem)
      self.focusItem = nil
    }
    store.stop()
  }
}
