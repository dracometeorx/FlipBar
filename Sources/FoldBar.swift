import AppKit
import SwiftUI

@main @MainActor final class FoldBar: NSObject, NSApplicationDelegate, NSPopoverDelegate {
  let store = Store()
  let panel = NSPopover()
  private lazy var settingsWindow = SettingsWindowController(store: store)
  private let pageHUD = PageFlipHUD()
  private var item: NSStatusItem!
  private var focusItem: NSStatusItem?
  private var wheel = WheelGate()
  private var globalScroll: Any?
  private var localScroll: Any?
  private var idle: Timer?
  private var liveTimer: Timer?
  private var swapIdle: Timer?
  private var swapLastTouch = Date()
  private var swapMonitor: Any?
  private var lastTouch = Date()
  private var events: Any?
  private var lastDismiss = Date.distantPast

  static func main() {
    let app = NSApplication.shared
    let delegate = FoldBar()
    app.setActivationPolicy(.accessory)
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    installMainMenu()
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.autosaveName = "FoldBar"
    if let button = item.button {
      button.image = NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "FoldBar")
      button.toolTip = "FoldBar · 点击展开，右键管理"
      button.target = self
      button.action = #selector(clicked)
      button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }
    panel.behavior = .transient
    panel.animates = false
    panel.delegate = self
    let host = NSHostingController(rootView: Panel(store: store))
    host.sizingOptions = [.preferredContentSize]
    panel.contentViewController = host
    store.changeWheel = { [weak self] in self?.installScroll() }
    store.close = { [weak self] in self?.panel.performClose(nil) }
    store.closeImmediate = { [weak self] in self?.closeWithoutAnimation() }
    store.show = { [weak self] in self?.open() }
    store.appearanceChanged = { [weak self] in self?.updateStatusButton() }
    store.focusChanged = { [weak self] in self?.updateFocusStatusItem() }
    store.swapStateChanged = { [weak self] in self?.syncSwapMonitor() }
    store.openSettingsWindow = { [weak self] section in self?.showSettings(section) }
    store.ownStatusItemFrame = { [weak self] in self?.ownStatusItemQuartzFrame() }
    store.start()
    updateStatusButton()
    updateFocusStatusItem()
    installScroll()
    if !store.trusted || store.layout.order.isEmpty {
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
      withTitle: "设置…", action: #selector(openGeneralSettings), keyEquivalent: ",")
    prefsItem.target = self
    appMenu.addItem(.separator())
    let quitItem = appMenu.addItem(
      withTitle: "退出 FoldBar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    quitItem.target = NSApp
    appMenuItem.submenu = appMenu
    mainMenu.addItem(appMenuItem)

    let editMenuItem = NSMenuItem()
    let editMenu = NSMenu(title: "编辑")
    editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
    editMenu.addItem(.separator())
    editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    editMenuItem.submenu = editMenu
    mainMenu.addItem(editMenuItem)

    let windowMenuItem = NSMenuItem()
    let windowMenu = NSMenu(title: "窗口")
    windowMenu.addItem(
      withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    windowMenuItem.submenu = windowMenu
    mainMenu.addItem(windowMenuItem)

    NSApp.mainMenu = mainMenu
  }

  private func ownStatusItemQuartzFrame() -> CGRect? {
    guard item?.isVisible != false,
      let rect = item?.button?.window?.frame,
      let primaryHeight = NSScreen.screens.first?.frame.height
    else { return nil }
    return CGRect(
      x: rect.minX,
      y: primaryHeight - rect.maxY,
      width: rect.width,
      height: rect.height
    )
  }

  private func showSettings(_ section: SettingsSection) {
    panel.performClose(nil)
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
      panel.performClose(nil)
      let menu = NSMenu()
      let modes: [(String, PanelStyle, Selector)] = [
        ("网格模式", .grid, #selector(useGridMode)),
        ("横条模式", .bar, #selector(useBarMode)),
        ("菜单栏翻页模式", .swap, #selector(useSwapMode)),
      ]
      for (title, style, action) in modes {
        let modeItem = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        modeItem.target = self
        modeItem.state = store.appearance.panelStyle == style ? .on : .off
      }
      if store.isSwapMode {
        if store.enabled {
          menu.addItem(.separator())
          for (index, page) in store.layout.pages.enumerated() {
            let pageItem = menu.addItem(
              withTitle: page.name, action: #selector(jumpToPage(_:)), keyEquivalent: "")
            pageItem.target = self
            pageItem.tag = index
            pageItem.state = store.activePageIndex == index ? .on : .off
          }
          menu.addItem(.separator())
        }
        let panelItem = menu.addItem(
          withTitle: "打开图标面板", action: #selector(openPanelView), keyEquivalent: "")
        panelItem.target = self
      }
      menu.addItem(.separator())
      let settingsItem = menu.addItem(
        withTitle: "打开设置…", action: #selector(openGeneralSettings), keyEquivalent: ",")
      settingsItem.target = self
      let manageItem = menu.addItem(
        withTitle: "管理图标…", action: #selector(manage), keyEquivalent: "")
      manageItem.target = self
      let appearanceItem = menu.addItem(
        withTitle: "外观设置…", action: #selector(openAppearance), keyEquivalent: "")
      appearanceItem.target = self
      if store.appearance.captureLiveIcons && store.screenCaptureGranted {
        let captureItem = menu.addItem(
          withTitle: "更新真实菜单栏图标", action: #selector(recaptureIcons), keyEquivalent: "")
        captureItem.target = self
        captureItem.isEnabled = !store.capturingIcons
      }
      menu.addItem(.separator())
      if store.enabled {
        let restoreItem = menu.addItem(
          withTitle: "全部显示", action: #selector(restore), keyEquivalent: "")
        restoreItem.target = self
      } else {
        let enableItem = menu.addItem(
          withTitle: "开启收纳", action: #selector(enableHiding), keyEquivalent: "")
        enableItem.target = self
        enableItem.isEnabled = store.canEnable
      }
      let quitItem = menu.addItem(
        withTitle: "退出 FoldBar", action: #selector(quit), keyEquivalent: "q")
      quitItem.target = self
      if let button = item.button {
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 4), in: button)
      }
    } else if panel.isShown {
      panel.performClose(nil)
    } else if store.isSwapMode && store.enabled && store.canEnable {
      let prev = store.activePageIndex
      store.toggleSwap()
      if store.activePageIndex != prev {
        let pos = store.navigablePagePosition()
        pageHUD.show(
          pageIndex: pos.index,
          pageCount: pos.count,
          pageName: store.activePageName,
          direction: store.activePageIndex > prev ? 1 : -1,
          boundaryHit: false,
          animate: store.appearance.animateTransitions,
          anchorFrame: item.isVisible ? item.button?.window?.frame : nil,
          screen: item.button?.window?.screen
        )
      }
    } else if Date().timeIntervalSince(lastDismiss) > 0.18 {
      open()
    }
  }

  @objc private func jumpToPage(_ sender: NSMenuItem) {
    store.setActivePage(sender.tag)
  }
  @objc private func useGridMode() { store.setPanelStyle(.grid) }
  @objc private func useBarMode() { store.setPanelStyle(.bar) }
  @objc private func useSwapMode() { store.setPanelStyle(.swap) }
  @objc private func openPanelView() {
    if store.swapped { store.setSwapped(false) }
    open()
  }
  @objc private func openGeneralSettings() { showSettings(.general) }
  @objc private func manage() { showSettings(.icons) }
  @objc private func openAppearance() { showSettings(.appearance) }
  @objc private func recaptureIcons() { store.recaptureLiveIcons() }
  @objc private func focusClicked() { store.openFocus() }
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
        target.autosaveName = "FoldBarFocusProxy"
        focusItem = target
      }
      if let button = target.button {
        let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
        let image =
          NSImage(
            systemSymbolName: store.focusInfo.symbolName,
            accessibilityDescription: store.focusInfo.displayLabel
          )?.withSymbolConfiguration(config)
          ?? NSImage(systemSymbolName: "moon.fill", accessibilityDescription: "专注模式")
        image?.isTemplate = true
        button.image = image
        button.title = ""
        button.imagePosition = .imageOnly
        button.toolTip = "\(store.focusInfo.displayLabel)（FoldBar 代显 · 点击打开专注模式）"
        button.target = self
        button.action = #selector(focusClicked)
      }
    } else if let existing = focusItem {
      NSStatusBar.system.removeStatusItem(existing)
      focusItem = nil
    }
  }

  private func updateStatusButton() {
    guard let item, let button = item.button else { return }
    panel.animates = store.appearance.animateTransitions
    let hideIcon = store.shouldHideOwnStatusItem
    item.isVisible = !hideIcon
    if hideIcon {
      if panel.isShown { panel.performClose(nil) }
      updateFocusStatusItem()
      return
    }
    let isOpen = panel.isShown || store.swapped
    let isActive = store.active || store.swapped
    let count = store.hiddenCount
    let symbolName = store.appearance.menuBarIcon.symbolName(isOpen: isOpen, isActive: isActive)
    let config = NSImage.SymbolConfiguration(
      pointSize: 13.5, weight: isActive ? .semibold : .regular)
    let image =
      NSImage(systemSymbolName: symbolName, accessibilityDescription: "FoldBar")?
      .withSymbolConfiguration(config)
      ?? NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "FoldBar")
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
  }

  private func isPointInMenuBar(_ loc: NSPoint) -> Bool {
    guard let screen = NSScreen.screens.first(where: { $0.frame.contains(loc) }) else {
      return false
    }
    let band = max(screen.safeAreaInsets.top, NSStatusBar.system.thickness) + 6
    return loc.y >= screen.frame.maxY - band
  }

  private func syncSwapMonitor() {
    swapIdle?.invalidate()
    swapIdle = nil
    if let swapMonitor {
      NSEvent.removeMonitor(swapMonitor)
      self.swapMonitor = nil
    }
    if store.swapped && !store.reordering && store.swapAutoReturnSeconds > 0 {
      swapLastTouch = Date()
      swapIdle = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
        Task { @MainActor in
          guard let self, self.store.swapped, !self.store.reordering,
            self.store.swapAutoReturnSeconds > 0
          else {
            return
          }
          if Date().timeIntervalSince(self.swapLastTouch)
            >= TimeInterval(self.store.swapAutoReturnSeconds)
            && !self.isPointInMenuBar(NSEvent.mouseLocation)
          {
            self.store.setActivePage(0)
          }
        }
      }
      swapMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown]) {
        [weak self] _ in
        guard let self else { return }
        if self.isPointInMenuBar(NSEvent.mouseLocation) {
          self.swapLastTouch = Date()
        }
      }
    }
    updateStatusButton()
  }

  private func closeWithoutAnimation() {
    guard panel.isShown else { return }
    let previous = panel.animates
    panel.animates = false
    panel.performClose(nil)
    panel.animates = previous
  }

  func open() {
    guard let b = item.button else { return }
    let visibleWidth = b.window?.screen?.visibleFrame.width ?? 600
    store.barMaxWidth = min(560, max(280, visibleWidth - 48))
    panel.animates = store.appearance.animateTransitions
    store.refresh()
    if panel.isShown { return }
    panel.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
    updateStatusButton()
    panel.contentViewController?.view.window?.makeKey()
    lastTouch = Date()
    idle?.invalidate()
    idle = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.checkIdle() }
    }
    liveTimer?.invalidate()
    if !store.active && store.appearance.captureLiveIcons && store.screenCaptureGranted {
      liveTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
        Task { @MainActor in
          guard let self, !self.store.active, self.store.appearance.captureLiveIcons,
            self.store.screenCaptureGranted
          else { return }
          self.store.captureVisibleIconsIfNeeded(from: self.store.entries)
        }
      }
    }
    if let events { NSEvent.removeMonitor(events) }
    events = NSEvent.addLocalMonitorForEvents(matching: [
      .keyDown, .leftMouseDown, .scrollWheel, .mouseMoved,
    ]) { [weak self] event in
      self?.lastTouch = Date()
      if event.type == .keyDown && event.keyCode == 53 {
        self?.panel.performClose(nil)
        return nil
      }
      return event
    }
  }

  private func checkIdle() {
    guard store.autoClose && Date().timeIntervalSince(lastTouch) >= 15 else {
      return
    }
    if let frame = panel.contentViewController?.view.window?.frame,
      frame.contains(NSEvent.mouseLocation)
    {
      return
    }
    panel.performClose(nil)
  }

  func popoverDidClose(_ notification: Notification) {
    lastDismiss = Date()
    store.hoveredTileID = nil
    idle?.invalidate()
    idle = nil
    liveTimer?.invalidate()
    liveTimer = nil
    if let events {
      NSEvent.removeMonitor(events)
      self.events = nil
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
    let loc = NSEvent.mouseLocation
    guard !panel.isShown, let screen = NSScreen.screens.first(where: { $0.frame.contains(loc) })
    else { return }
    let f = screen.frame
    let hit =
      loc.x >= f.midX
      && loc.y >= f.maxY - max(screen.safeAreaInsets.top, NSStatusBar.system.thickness)
    let dy = Double(event.scrollingDeltaY)
    let isSwapActive = store.isSwapMode && store.enabled && store.canEnable
    if isSwapActive {
      guard abs(dy) >= 0.8 else { return }
      let direction = dy < 0 ? 1 : -1
      // On Page 1, scrolling up does nothing silently (no bounce, no cooldown).
      if hit && store.activePageIndex == 0 && direction < 0 {
        return
      }
      if wheel.accept(
        time: event.timestamp, delta: dy, onBar: hit,
        momentum: !event.momentumPhase.isEmpty)
      {
        let moved = store.stepPage(by: direction)
        let pos = store.navigablePagePosition()
        pageHUD.show(
          pageIndex: pos.index,
          pageCount: pos.count,
          pageName: store.activePageName,
          direction: direction,
          boundaryHit: !moved && direction > 0,
          animate: store.appearance.animateTransitions,
          anchorFrame: item.isVisible ? item.button?.window?.frame : nil,
          screen: screen
        )
      }
      return
    }
    if wheel.accept(
      time: event.timestamp, delta: dy, onBar: hit,
      momentum: !event.momentumPhase.isEmpty)
    {
      open()
    }
  }

  func applicationWillTerminate(_ notification: Notification) {
    pageHUD.hideImmediate()
    idle?.invalidate()
    liveTimer?.invalidate()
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
