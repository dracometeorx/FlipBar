import AppKit
import SwiftUI

@MainActor final class SettingsWindowController: NSWindowController, NSWindowDelegate {
  private let store: Store

  init(store: Store) {
    self.store = store
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 820, height: 580),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered,
      defer: false
    )
    window.title = L10n.tr("window.settings.title")
    window.titlebarAppearsTransparent = true
    window.titleVisibility = .hidden
    window.minSize = NSSize(width: 700, height: 500)
    window.isReleasedWhenClosed = false
    window.tabbingMode = .disallowed
    window.toolbarStyle = .unified
    window.contentViewController = NSHostingController(rootView: SettingsView(store: store))
    window.center()
    window.setFrameAutosaveName("FlipBarSettingsWindow")
    super.init(window: window)
    window.delegate = self
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  func refreshTitle() {
    window?.title = L10n.tr("window.settings.title")
  }

  func show(section: SettingsSection) {
    store.settingsSection = section
    store.refresh()
    NSApp.activate(ignoringOtherApps: true)
    showWindow(nil)
    window?.makeKeyAndOrderFront(nil)
  }

  func windowWillClose(_ notification: Notification) {
    store.hoveredRowID = nil
    store.endDrag()
    store.setRepositioningHUD(false)
  }
}
