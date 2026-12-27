import AppKit
import SwiftUI

@main @MainActor final class FoldBar: NSObject, NSApplicationDelegate {
  let store = Store()
  private lazy var settingsWindow = SettingsWindowController(store: store)
  private let pageHUD = PageFlipHUD()
  private let barTransition = MenuBarSlideTransition()
  private var item: NSStatusItem!
  private var focusItem: NSStatusItem?
  private var wheel = WheelGate()
  private var globalScroll: Any?
  private var localScroll: Any?
  private var swapIdle: Timer?
  private var swapLastTouch = Date()
  private var swapMonitor: Any?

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
      button.toolTip = "FoldBar · 滚动或点击翻页，右键管理"
      button.target = self
      button.action = #selector(clicked)
      button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }
    store.changeWheel = { [weak self] in self?.installScroll() }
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
            withTitle: page.name, action: #selector(jumpToPage(_:)), keyEquivalent: "")
          pageItem.target = self
          pageItem.tag = index
          pageItem.state = store.activePageIndex == index ? .on : .off
        }
        menu.addItem(.separator())
      }
      let settingsItem = menu.addItem(
        withTitle: "打开设置…", action: #selector(openGeneralSettings), keyEquivalent: ",")
      settingsItem.target = self
      let manageItem = menu.addItem(
        withTitle: "菜单栏布局…", action: #selector(manage), keyEquivalent: "")
      manageItem.target = self
      let appearanceItem = menu.addItem(
        withTitle: "外观与菜单栏…", action: #selector(openAppearance), keyEquivalent: "")
      appearanceItem.target = self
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
    } else if store.enabled && store.canEnable {
      flipPage(on: item.button?.window?.screen, direction: 1)
    } else {
      showSettings(store.trusted ? .icons : .permissions)
    }
  }

  private func stationaryRightBoundary(toPage nextPage: Int) -> CGFloat? {
    let baseItems = store.liveDescriptors
    let stationaryKeys = store.layout.trailingStationaryPinnedKeys(
      fromPage: store.activePageIndex,
      toPage: nextPage,
      liveItems: baseItems
    )
    guard !stationaryKeys.isEmpty else { return nil }

    var relevantBundles = Set(stationaryKeys.map { ItemKey.bundle(from: $0) })
    let oldIdx =
      store.layout.pages.indices.contains(store.activePageIndex) ? store.activePageIndex : 0
    let newIdx = store.layout.pages.indices.contains(nextPage) ? nextPage : 0
    relevantBundles.formUnion(store.layout.pages[oldIdx].apps)
    relevantBundles.formUnion(store.layout.pages[newIdx].apps)

    let freshFrames = MenuAccess.liveFramesByItemKey(
      forBundles: relevantBundles,
      ownFrame: ownStatusItemQuartzFrame()
    )
    let freshItems: [ItemDescriptor] = baseItems.map { item in
      guard relevantBundles.contains(item.bundle) else { return item }
      return ItemDescriptor(
        key: item.key,
        bundle: item.bundle,
        name: item.name,
        subLabel: item.subLabel,
        frame: freshFrames[item.key],
        isSystem: item.isSystem,
        symbolName: item.symbolName
      )
    }
    return store.layout.changingRightEdgeX(
      fromPage: store.activePageIndex,
      toPage: nextPage,
      liveItems: freshItems
    )
  }

  private func flipPage(on screen: NSScreen?, direction: Int) {
    let nextIdx = store.layout.nextActivePageIndex(
      from: store.activePageIndex,
      running: Set(store.apps.compactMap(\.bundleIdentifier)),
      detected: Set(store.entries.map(\.bundle))
    )
    let stationaryX = stationaryRightBoundary(toPage: nextIdx)
    barTransition.run(
      screen: screen,
      direction: direction,
      stationaryRightX: stationaryX,
      animate: store.appearance.animateTransitions,
      performSwap: { [weak self] onSettled in
        guard let self else { onSettled(); return false }
        let prev = self.store.activePageIndex
        self.store.toggleSwap(onSettled: onSettled)
        return self.store.activePageIndex != prev
      },
      onDissolveStart: { [weak self] in
        guard let self else { return }
        let pos = self.store.navigablePagePosition()
        self.pageHUD.show(
          pageIndex: pos.index,
          pageCount: pos.count,
          pageName: self.store.activePageName,
          animate: self.store.appearance.animateTransitions,
          screen: screen
        )
      }
    )
  }

  @objc private func jumpToPage(_ sender: NSMenuItem) {
    let targetIndex = sender.tag
    let screen = item.button?.window?.screen
    let direction = targetIndex >= store.activePageIndex ? 1 : -1
    let stationaryX = stationaryRightBoundary(toPage: targetIndex)
    barTransition.run(
      screen: screen,
      direction: direction,
      stationaryRightX: stationaryX,
      animate: store.appearance.animateTransitions,
      performSwap: { [weak self] onSettled in
        guard let self else { onSettled(); return false }
        let prev = self.store.activePageIndex
        self.store.setActivePage(targetIndex, onSettled: onSettled)
        return self.store.activePageIndex != prev
      },
      onDissolveStart: { [weak self] in
        guard let self else { return }
        let pos = self.store.navigablePagePosition()
        self.pageHUD.show(
          pageIndex: pos.index,
          pageCount: pos.count,
          pageName: self.store.activePageName,
          animate: self.store.appearance.animateTransitions,
          screen: screen
        )
      }
    )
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
        title: "当前：\(store.focusInfo.displayLabel)", action: nil, keyEquivalent: "")
      titleItem.isEnabled = false
      menu.addItem(titleItem)
      menu.addItem(.separator())

      let ccItem = menu.addItem(
        withTitle: "打开控制中心", action: #selector(openControlCenterFromFocus), keyEquivalent: "")
      ccItem.target = self

      let settingsItem = menu.addItem(
        withTitle: "打开专注模式设置…", action: #selector(openFocusSettingsFromFocus), keyEquivalent: "")
      settingsItem.target = self

      let refreshItem = menu.addItem(
        withTitle: "刷新专注状态", action: #selector(refreshFocusFromMenu), keyEquivalent: "")
      refreshItem.target = self

      menu.addItem(.separator())
      let foldBarItem = menu.addItem(
        withTitle: "打开 FoldBar 设置…", action: #selector(openFoldBarSettingsFromFocus), keyEquivalent: "")
      foldBarItem.target = self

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
  @objc private func openFoldBarSettingsFromFocus() { showSettings(.permissions) }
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
          ?? NSImage(systemSymbolName: "moon.fill", accessibilityDescription: "专注模式")?
          .withSymbolConfiguration(config)
        image?.isTemplate = true
        button.image = image
        button.title = ""
        button.imagePosition = .imageOnly
        button.toolTip =
          "\(store.focusInfo.displayLabel)（FoldBar 代显 · 左键打开控制中心，右键更多，按住 ⌘ 可拖动位置）"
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
    guard let item, let button = item.button else { return }
    let hideIcon = store.shouldHideOwnStatusItem
    item.isVisible = !hideIcon
    if hideIcon {
      updateFocusStatusItem()
      return
    }
    let isOpen = store.swapped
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
            self.barTransition.run(
              screen: self.item.button?.window?.screen ?? NSScreen.main,
              direction: -1,
              stationaryRightX: self.stationaryRightBoundary(toPage: 0),
              animate: self.store.appearance.animateTransitions,
              performSwap: { [weak self] onSettled in
                guard let self else { onSettled(); return false }
                let prev = self.store.activePageIndex
                self.store.setActivePage(0, onSettled: onSettled)
                return self.store.activePageIndex != prev
              },
              onDissolveStart: {}
            )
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
    guard store.enabled && store.canEnable else { return }
    let loc = NSEvent.mouseLocation
    guard let screen = NSScreen.screens.first(where: { $0.frame.contains(loc) })
    else { return }
    let f = screen.frame
    let hit =
      loc.x >= f.midX
      && loc.y >= f.maxY - max(screen.safeAreaInsets.top, NSStatusBar.system.thickness)
    let dy = Double(event.scrollingDeltaY)
    if wheel.accept(
      time: event.timestamp, delta: dy, onBar: hit,
      momentum: !event.momentumPhase.isEmpty)
    {
      flipPage(on: screen, direction: dy < 0 ? 1 : -1)
    }
  }

  func applicationWillTerminate(_ notification: Notification) {
    barTransition.hideImmediate()
    pageHUD.hideImmediate()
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
