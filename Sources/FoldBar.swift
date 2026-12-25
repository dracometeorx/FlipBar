import AppKit
import SwiftUI

@main @MainActor final class FoldBar: NSObject, NSApplicationDelegate, NSPopoverDelegate {
  let store = Store()
  let panel = NSPopover()
  private var item: NSStatusItem!
  private var wheel = WheelGate()
  private var globalScroll: Any?
  private var localScroll: Any?
  private var idle: Timer?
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
    store.show = { [weak self] in self?.open() }
    store.start()
    installScroll()
    if !store.trusted || store.layout.order.isEmpty {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.open() }
    }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    store.setEnabled(false)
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
      let commands: [(String, Selector)] = [
        ("管理图标…", #selector(manage)),
        ("全部显示", #selector(restore)), ("退出 FoldBar", #selector(quit)),
      ]
      for (text, action) in commands {
        let option = menu.addItem(withTitle: text, action: action, keyEquivalent: "")
        option.target = self
      }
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
  @objc private func manage() {
    store.editing = true
    open()
  }
  @objc private func restore() { store.setEnabled(false) }
  @objc private func quit() { NSApp.terminate(nil) }
  func open() {
    guard let b = item.button else { return }
    store.refresh()
    if panel.isShown { return }
    panel.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
    panel.contentViewController?.view.window?.makeKey()
    lastTouch = Date()
    idle?.invalidate()
    idle = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.checkIdle() }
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
    idle?.invalidate()
    idle = nil
    if let events {
      NSEvent.removeMonitor(events)
      self.events = nil
    }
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
  func applicationWillTerminate(_ notification: Notification) { store.stop() }
}
