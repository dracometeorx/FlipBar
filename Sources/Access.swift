import AppKit
import ApplicationServices

struct Extra: Identifiable, Equatable {
  let bundle: String
  let pid: pid_t
  let index: Int
  let name: String
  let title: String
  let frame: CGRect?
  var id: String { "\(pid):\(index)" }
  var iconKey: String { title.isEmpty ? "\(bundle)#\(index)" : "\(bundle)#\(index)#\(title)" }
  var fallbackIconKey: String { "\(bundle)#\(index)" }

  init(
    bundle: String, pid: pid_t, index: Int, name: String, title: String, frame: CGRect? = nil
  ) {
    self.bundle = bundle
    self.pid = pid
    self.index = index
    self.name = name
    self.title = title
    self.frame = frame
  }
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

  private static func stringValue(_ item: AXUIElement, _ key: String) -> String {
    guard let raw = read(item, key) else { return "" }
    if let s = raw as? String { return s }
    if let n = raw as? NSNumber { return n.stringValue }
    return ""
  }

  private static func label(_ item: AXUIElement) -> String {
    for key in [kAXDescriptionAttribute, kAXTitleAttribute] {
      let s = stringValue(item, key)
      if !s.isEmpty { return String(s.prefix(64)) }
    }
    return ""
  }

  private static func frame(of item: AXUIElement) -> CGRect? {
    guard let posRef = read(item, kAXPositionAttribute),
      let sizeRef = read(item, kAXSizeAttribute),
      CFGetTypeID(posRef) == AXValueGetTypeID(),
      CFGetTypeID(sizeRef) == AXValueGetTypeID()
    else { return nil }
    let posValue = posRef as! AXValue
    let sizeValue = sizeRef as! AXValue
    var pos = CGPoint.zero
    var size = CGSize.zero
    guard AXValueGetValue(posValue, .cgPoint, &pos),
      AXValueGetValue(sizeValue, .cgSize, &size),
      pos.x.isFinite, pos.y.isFinite,
      size.width.isFinite, size.height.isFinite,
      size.width > 0, size.height > 0
    else { return nil }
    return CGRect(origin: pos, size: size)
  }

  static func scan(_ bundle: String, _ pid: pid_t, _ name: String) -> [Extra] {
    guard trusted(), Layout.eligible(bundle) else { return [] }
    return children(pid).enumerated().map { index, item in
      AXUIElementSetMessagingTimeout(item, 0.18)
      return Extra(
        bundle: bundle, pid: pid, index: index, name: name, title: label(item),
        frame: frame(of: item))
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

  static func scanFocus() -> FocusInfo {
    guard trusted(),
      let cc = NSRunningApplication.runningApplications(
        withBundleIdentifier: "com.apple.controlcenter"
      ).first
    else { return .inactive }
    let alwaysShown =
      (UserDefaults(suiteName: "com.apple.controlcenter")?.object(
        forKey: "NSStatusItem Visible FocusModes") as? Int) == 1
    for child in children(cc.processIdentifier) {
      AXUIElementSetMessagingTimeout(child, 0.18)
      let identifier = stringValue(child, kAXIdentifierAttribute)
      let desc = stringValue(child, kAXDescriptionAttribute)
      let title = stringValue(child, kAXTitleAttribute)
      let rawValue = stringValue(child, kAXValueAttribute)
      let info = FocusClassifier.classify(
        identifier: identifier,
        description: desc,
        title: title,
        value: rawValue.isEmpty ? nil : rawValue,
        alwaysShownInMenuBar: alwaysShown
      )
      if info.isActive {
        return info
      }
    }
    return .inactive
  }

  static func openFocus() -> Bool {
    if trusted(),
      let cc = NSRunningApplication.runningApplications(
        withBundleIdentifier: "com.apple.controlcenter"
      ).first
    {
      for child in children(cc.processIdentifier) {
        AXUIElementSetMessagingTimeout(child, 0.25)
        let identifier = stringValue(child, kAXIdentifierAttribute)
        let desc = stringValue(child, kAXDescriptionAttribute)
        let title = stringValue(child, kAXTitleAttribute)
        if FocusClassifier.isFocusItem(identifier: identifier, description: desc, title: title) {
          AXUIElementSetMessagingTimeout(child, 1.2)
          let result = AXUIElementPerformAction(child, kAXPressAction as CFString)
          if result == .success { return true }
          if result == .actionUnsupported || result == .notImplemented {
            if AXUIElementPerformAction(child, kAXShowMenuAction as CFString) == .success {
              return true
            }
          }
        }
      }
    }
    if let url = URL(string: "x-apple.systempreferences:com.apple.Focus-Settings.extension") {
      return NSWorkspace.shared.open(url)
    }
    return false
  }
}
