import AppKit
import ApplicationServices

struct Extra: Identifiable, Equatable {
  let bundle: String
  let pid: pid_t
  let index: Int
  let name: String
  let title: String
  var id: String { "\(pid):\(index)" }
}

enum MenuAccess {
  static func trusted() -> Bool { AXIsProcessTrusted() }

  static func request() {
    // Only invoked by an explicit user click. Do not request screen capture.
    let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    if !AXIsProcessTrustedWithOptions(opts),
      let url = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    {
      NSWorkspace.shared.open(url)
    }
  }

  private static func read(_ object: AXUIElement, _ key: String) -> CFTypeRef? {
    var result: CFTypeRef?
    return AXUIElementCopyAttributeValue(object, key as CFString, &result) == .success
      ? result : nil
  }

  private static func children(_ pid: pid_t) -> [AXUIElement] {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.22)
    guard let ref = read(app, "AXExtrasMenuBar"),
      CFGetTypeID(ref) == AXUIElementGetTypeID()
    else { return [] }
    let bar = ref as! AXUIElement
    AXUIElementSetMessagingTimeout(bar, 0.22)
    return read(bar, kAXChildrenAttribute) as? [AXUIElement] ?? []
  }
  private static func label(_ item: AXUIElement) -> String {
    for key in [kAXDescriptionAttribute, kAXTitleAttribute] {
      if let s = read(item, key) as? String, !s.isEmpty { return String(s.prefix(64)) }
    }
    return ""
  }
  static func scan(_ bundle: String, _ pid: pid_t, _ name: String) -> [Extra] {
    guard trusted(), Layout.eligible(bundle) else { return [] }
    return children(pid).enumerated().map { index, item in
      AXUIElementSetMessagingTimeout(item, 0.18)
      return Extra(bundle: bundle, pid: pid, index: index, name: name, title: label(item))
    }
  }
  // Reacquire the actual status item after any relaunch or layout change.
  static func open(_ entry: Extra) -> Bool {
    guard trusted(),
      NSRunningApplication(processIdentifier: entry.pid)?.bundleIdentifier == entry.bundle
    else { return false }
    let choices = children(entry.pid)
    guard choices.indices.contains(entry.index) else { return false }
    var item = choices[entry.index]
    if choices.count > 1 && !entry.title.isEmpty && label(item) != entry.title {
      guard let match = choices.first(where: { label($0) == entry.title }) else { return false }
      item = match
    }
    AXUIElementSetMessagingTimeout(item, 1.5)
    let result = AXUIElementPerformAction(item, kAXPressAction as CFString)
    if result == .actionUnsupported || result == .notImplemented {
      return AXUIElementPerformAction(item, kAXShowMenuAction as CFString) == .success
    }
    return result == .success
  }
}
