import AppKit
import SwiftUI

@main @MainActor final class FoldBar: NSObject, NSApplicationDelegate, NSPopoverDelegate {
  let store = Store()
  let panel = NSPopover()
  private var item: NSStatusItem!
  private var focusItem: NSStatusItem?
  private var wheel = WheelGate()
  private var globalScroll: Any?
  private var localScroll: Any?
  private var idle: Timer?
  private var liveTimer: Timer?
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
    store.start()
    updateStatusButton()
    updateFocusStatusItem()
    installScroll()
    if !store.trusted || store.layout.order.isEmpty {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.open() }
    }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    store.setEnabled(false)
    store.managerTab = .apps
    store.editing = true
    open()
    return false
  }
  @objc private func clicked() {
    if NSApp.currentEvent?.type == .rightMouseUp
      || NSApp.currentEvent?.modifierFlags.contains(.control) == true
    {
      panel.performClose(nil)
      let menu = NSMenu()
      let styleTitle = store.appearance.panelStyle == .grid ? "切换为横条模式" : "切换为网格模式"
      let styleItem = menu.addItem(
        withTitle: styleTitle, action: #selector(toggleStyle), keyEquivalent: "")
      styleItem.target = self
      menu.addItem(.separator())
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
        withTitle: "退出 FoldBar", action: #selector(quit), keyEquivalent: "")
      quitItem.target = self
      if let button = item.button {
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 4), in: button)
      }
    } else if panel.isShown {
      panel.performClose(nil)
    } else if Date().timeIntervalSince(lastDismiss) > 0.18 {
      store.editing = false
      open()
    }
  }
  @objc private func toggleStyle() {
    store.setPanelStyle(store.appearance.panelStyle == .grid ? .bar : .grid)
  }
  @objc private func manage() {
    store.managerTab = .apps
    store.editing = true
    open()
  }
  @objc private func openAppearance() {
    store.managerTab = .appearance
    store.editing = true
    open()
  }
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
    guard let button = item?.button else { return }
    panel.animates = store.appearance.animateTransitions
    let isOpen = panel.isShown
    let isActive = store.active
    let count = store.hiddenCount
    let symbolName = store.appearance.menuBarIcon.symbolName(isOpen: isOpen, isActive: isActive)
    let config = NSImage.SymbolConfiguration(
      pointSize: 13.5, weight: isActive ? .semibold : .regular)
    let image =
      NSImage(systemSymbolName: symbolName, accessibilityDescription: "FoldBar")?
      .withSymbolConfiguration(config)
      ?? NSImage(systemSymbolName: "chevron.down", accessibilityDescription: "FoldBar")
    image?.isTemplate = true
    let title = store.appearance.statusItemTitle(active: isActive, hiddenCount: count)
    item.length = title.isEmpty ? NSStatusItem.squareLength : NSStatusItem.variableLength
    button.image = image
    button.title = title
    button.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
    button.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
    button.toolTip = store.appearance.statusItemTooltip(
      enabled: store.enabled, active: isActive, hiddenCount: count)
    updateFocusStatusItem()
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
    guard !store.editing && store.autoClose && Date().timeIntervalSince(lastTouch) >= 15 else {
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
    store.hoveredRowID = nil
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
    if wheel.accept(
      time: event.timestamp, delta: Double(event.scrollingDeltaY), onBar: hit,
      momentum: !event.momentumPhase.isEmpty)
    {
      store.editing = false
      open()
    }
  }
  func applicationWillTerminate(_ notification: Notification) {
    idle?.invalidate()
    liveTimer?.invalidate()
    if let focusItem {
      NSStatusBar.system.removeStatusItem(focusItem)
      self.focusItem = nil
    }
    store.stop()
  }
}
