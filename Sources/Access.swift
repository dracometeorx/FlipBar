import AppKit
import ApplicationServices

struct Extra: Identifiable, Equatable {
  let bundle: String
  let pid: pid_t
  let index: Int
  let name: String
  let title: String
  let identifier: String
  let itemKey: String
  let subLabel: String
  let frame: CGRect?
  let isSystem: Bool
  let symbolName: String?

  var id: String { "\(pid):\(index)" }
  var descriptor: ItemDescriptor {
    ItemDescriptor(
      key: itemKey,
      bundle: bundle,
      name: name,
      subLabel: subLabel,
      frame: frame,
      isSystem: isSystem,
      symbolName: symbolName
    )
  }

  init(
    bundle: String,
    pid: pid_t,
    index: Int,
    name: String,
    title: String,
    identifier: String = "",
    itemKey: String? = nil,
    subLabel: String = "",
    frame: CGRect? = nil,
    isSystem: Bool = false,
    symbolName: String? = nil
  ) {
    self.bundle = bundle
    self.pid = pid
    self.index = index
    self.name = name
    self.title = title
    self.identifier = identifier
    self.itemKey = itemKey ?? (title.isEmpty ? "\(bundle)#\(index)" : "\(bundle)#\(index)#\(title)")
    self.subLabel = subLabel
    self.frame = frame
    self.isSystem = isSystem
    self.symbolName = symbolName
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

  private static func flattenMenuBarItems(_ elements: [AXUIElement], depth: Int = 0) -> [AXUIElement] {
    var result: [AXUIElement] = []
    for el in elements {
      AXUIElementSetMessagingTimeout(el, 0.18)
      let role = stringValue(el, kAXRoleAttribute)
      if role == (kAXMenuBarItemRole as String) {
        result.append(el)
      } else if depth < 2,
        role == (kAXGroupRole as String),
        let sub = read(el, kAXChildrenAttribute) as? [AXUIElement],
        !sub.isEmpty
      {
        let nested = flattenMenuBarItems(sub, depth: depth + 1)
        result.append(contentsOf: nested.isEmpty ? [el] : nested)
      } else {
        result.append(el)
      }
    }
    return result
  }

  private static func children(_ pid: pid_t) -> [AXUIElement] {
    let app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.22)
    guard let ref = read(app, "AXExtrasMenuBar"),
      CFGetTypeID(ref) == AXUIElementGetTypeID()
    else { return [] }
    let bar = ref as! AXUIElement
    AXUIElementSetMessagingTimeout(bar, 0.22)
    let directChildren = read(bar, kAXChildrenAttribute) as? [AXUIElement] ?? []
    return flattenMenuBarItems(directChildren)
  }

  private static func stringValue(_ item: AXUIElement, _ key: String) -> String {
    guard let raw = read(item, key) else { return "" }
    if let s = raw as? String { return s }
    if let n = raw as? NSNumber { return n.stringValue }
    return ""
  }

  private static func label(_ item: AXUIElement) -> String {
    for key in [kAXDescriptionAttribute, kAXTitleAttribute, kAXHelpAttribute] {
      let s = stringValue(item, key).trimmingCharacters(in: .whitespacesAndNewlines)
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
    let items = children(pid)
    let rawRows: [(index: Int, identifier: String, title: String, frame: CGRect?)] =
      items.enumerated().map { index, item in
        AXUIElementSetMessagingTimeout(item, 0.18)
        let identifier = String(stringValue(item, kAXIdentifierAttribute).prefix(64))
        let title = label(item)
        let rect = frame(of: item)
        return (index, identifier, title, rect)
      }

    var idCounts: [String: Int] = [:]
    var titleCounts: [String: Int] = [:]
    for row in rawRows {
      let cleanID = row.identifier.trimmingCharacters(in: .whitespacesAndNewlines)
      if !cleanID.isEmpty { idCounts[cleanID, default: 0] += 1 }
      let cleanTitle = row.title.trimmingCharacters(in: .whitespacesAndNewlines)
      if !cleanTitle.isEmpty { titleCounts[cleanTitle, default: 0] += 1 }
    }
    let dupIDs = Set(idCounts.filter { $0.value > 1 }.keys)
    let dupTitles = Set(titleCounts.filter { $0.value > 1 }.keys)
    let count = rawRows.count

    return rawRows.map { row in
      let key = ItemKey.make(
        bundle: bundle,
        identifier: row.identifier,
        title: row.title,
        index: row.index,
        siblingCount: count,
        duplicateIdentifiers: dupIDs,
        duplicateTitles: dupTitles
      )
      let sub = ItemKey.subLabel(
        identifier: row.identifier,
        title: row.title,
        index: row.index,
        siblingCount: count
      )
      return Extra(
        bundle: bundle,
        pid: pid,
        index: row.index,
        name: name,
        title: row.title,
        identifier: row.identifier,
        itemKey: key,
        subLabel: sub,
        frame: row.frame
      )
    }
  }

  static func scanSystemItems(ownFrame: CGRect?, batteryFrame: CGRect? = nil) -> [Extra] {
    guard trusted() else { return [] }
    let systemBundles = [
      "com.apple.MenuBarAgent",
      "com.apple.controlcenter",
      "com.apple.TextInputMenuAgent",
      "com.apple.systemuiserver",
    ]
    var results: [Extra] = []
    var seenIdentifiers = Set<String>()

    for bundle in systemBundles {
      guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first
      else { continue }
      let items = children(app.processIdentifier)
      let rawRows: [(index: Int, identifier: String, title: String, frame: CGRect)] =
        items.enumerated().compactMap { index, item in
          AXUIElementSetMessagingTimeout(item, 0.18)
          let identifier = String(stringValue(item, kAXIdentifierAttribute).prefix(64))
          let title = label(item)
          if SystemItemInfo.isImmovableAnchor(
            bundle: bundle, identifier: identifier, title: title)
          {
            return nil
          }
          guard let rect = frame(of: item), rect.width >= 6, rect.height >= 6 else { return nil }
          return (index, identifier, title, rect)
        }

      var idCounts: [String: Int] = [:]
      var titleCounts: [String: Int] = [:]
      for row in rawRows {
        let cleanID = row.identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanID.isEmpty { idCounts[cleanID, default: 0] += 1 }
        let cleanTitle = row.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanTitle.isEmpty { titleCounts[cleanTitle, default: 0] += 1 }
      }
      let dupIDs = Set(idCounts.filter { $0.value > 1 }.keys)
      let dupTitles = Set(titleCounts.filter { $0.value > 1 }.keys)
      let count = rawRows.count
      let isMultiHost =
        bundle == "com.apple.MenuBarAgent"
        || bundle == "com.apple.controlcenter"
        || bundle == "com.apple.systemuiserver"

      for row in rawRows {
        let normID = row.identifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !normID.isEmpty && !seenIdentifiers.insert(normID).inserted {
          continue
        }
        let meta = SystemItemInfo.displayMetadata(
          bundle: bundle, identifier: row.identifier, title: row.title)
        let key = ItemKey.make(
          bundle: bundle,
          identifier: row.identifier,
          title: row.title,
          index: row.index,
          siblingCount: isMultiHost ? max(count, 2) : count,
          duplicateIdentifiers: dupIDs,
          duplicateTitles: dupTitles
        )
        results.append(
          Extra(
            bundle: bundle,
            pid: app.processIdentifier,
            index: row.index,
            name: meta.name,
            title: row.title,
            identifier: row.identifier,
            itemKey: key,
            subLabel: "",
            frame: row.frame,
            isSystem: true,
            symbolName: meta.symbol
          )
        )
      }
    }

    if let ownFrame, ownFrame.width >= 6, ownFrame.height >= 6 {
      results.append(
        Extra(
          bundle: Layout.own,
          pid: ProcessInfo.processInfo.processIdentifier,
          index: 0,
          name: "FlipBar",
          title: "FlipBar",
          identifier: "FlipBar",
          itemKey: Layout.own,
          subLabel: "",
          frame: ownFrame,
          isSystem: true,
          symbolName: nil
        )
      )
    }

    if let batteryFrame, batteryFrame.width >= 6, batteryFrame.height >= 6 {
      let batteryName = L10n.tr("battery.layout.name")
      results.append(
        Extra(
          bundle: Layout.batteryWidget,
          pid: ProcessInfo.processInfo.processIdentifier,
          index: 1,
          name: batteryName,
          title: batteryName,
          identifier: "FlipBarBatteryWidget",
          itemKey: Layout.batteryWidget,
          subLabel: "",
          frame: batteryFrame,
          isSystem: true,
          symbolName: "battery.100"
        )
      )
    }

    return results.sorted { ($0.frame?.midX ?? 0) < ($1.frame?.midX ?? 0) }
  }

  static func scanFocus() -> FocusInfo {
    guard trusted() else { return .inactive }
    let alwaysShown =
      (UserDefaults(suiteName: "com.apple.controlcenter")?.object(
        forKey: "NSStatusItem Visible FocusModes") as? Int) == 1
    for bundle in ["com.apple.MenuBarAgent", "com.apple.controlcenter"] {
      guard let host = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first
      else { continue }
      for child in children(host.processIdentifier) {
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
    }
    return .inactive
  }

  private static func controlCenterItem() -> AXUIElement? {
    guard trusted() else { return nil }
    for bundle in ["com.apple.MenuBarAgent", "com.apple.controlcenter"] {
      guard let host = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first
      else { continue }
      for child in children(host.processIdentifier) {
        AXUIElementSetMessagingTimeout(child, 0.25)
        let identifier = stringValue(child, kAXIdentifierAttribute).lowercased()
        if identifier.contains("controlcenter") || identifier.contains("bentobox") {
          return child
        }
      }
    }
    return nil
  }

  private static func controlCenterWindows() -> [AXUIElement] {
    guard let ccApp = NSRunningApplication.runningApplications(
      withBundleIdentifier: "com.apple.controlcenter"
    ).first else {
      return []
    }
    let ax = AXUIElementCreateApplication(ccApp.processIdentifier)
    AXUIElementSetMessagingTimeout(ax, 0.25)
    return (read(ax, kAXWindowsAttribute) as? [AXUIElement]) ?? []
  }

  private static func actionNames(of element: AXUIElement) -> [String] {
    var names: CFArray?
    guard AXUIElementCopyActionNames(element, &names) == .success, let arr = names as? [String]
    else {
      return []
    }
    return arr
  }

  private static func findFocusDetailsTrigger(
    in element: AXUIElement, depth: Int = 0
  ) -> (element: AXUIElement, action: String)? {
    if depth > 8 { return nil }
    AXUIElementSetMessagingTimeout(element, 0.18)
    let idLower = stringValue(element, kAXIdentifierAttribute).lowercased()
    if idLower.contains("focus-modes") {
      let actions = actionNames(of: element)
      if let detailsAction = FocusClassifier.focusDetailsActionName(in: actions) {
        return (element, detailsAction)
      }
    }
    if let kids = read(element, kAXChildrenAttribute) as? [AXUIElement] {
      for kid in kids {
        if let hit = findFocusDetailsTrigger(in: kid, depth: depth + 1) {
          return hit
        }
      }
    }
    return nil
  }

  private static func findFocusModuleGroup(in element: AXUIElement, depth: Int = 0) -> AXUIElement? {
    if depth > 8 { return nil }
    AXUIElementSetMessagingTimeout(element, 0.18)
    let id = stringValue(element, kAXIdentifierAttribute)
    if id == "module-FocusModes", actionNames(of: element).contains(kAXPressAction as String) {
      return element
    }
    if let kids = read(element, kAXChildrenAttribute) as? [AXUIElement] {
      for kid in kids {
        if let hit = findFocusModuleGroup(in: kid, depth: depth + 1) {
          return hit
        }
      }
    }
    return nil
  }

  static func openControlCenter() -> Bool {
    guard let ccItem = controlCenterItem() else { return false }
    AXUIElementSetMessagingTimeout(ccItem, 1.2)
    return AXUIElementPerformAction(ccItem, kAXPressAction as CFString) == .success
  }

  @discardableResult
  static func openFocusSettings() -> Bool {
    if let url = URL(string: "x-apple.systempreferences:com.apple.Focus-Settings.extension") {
      return NSWorkspace.shared.open(url)
    }
    return false
  }

  static func openFocus() -> Bool {
    if trusted() {
      for bundle in ["com.apple.MenuBarAgent", "com.apple.controlcenter"] {
        guard let host = NSRunningApplication.runningApplications(withBundleIdentifier: bundle).first
        else { continue }
        for child in children(host.processIdentifier) {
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

      guard let ccItem = controlCenterItem() else {
        return openFocusSettings()
      }
      if let openWin = controlCenterWindows().first {
        if let trigger = findFocusDetailsTrigger(in: openWin) {
          AXUIElementSetMessagingTimeout(trigger.element, 1.2)
          return AXUIElementPerformAction(trigger.element, trigger.action as CFString) == .success
        }
        AXUIElementSetMessagingTimeout(ccItem, 1.2)
        return AXUIElementPerformAction(ccItem, kAXPressAction as CFString) == .success
      }

      AXUIElementSetMessagingTimeout(ccItem, 1.2)
      let opened = AXUIElementPerformAction(ccItem, kAXPressAction as CFString) == .success
      if opened {
        for attempt in 0..<60 {
          if let win = controlCenterWindows().first {
            if let trigger = findFocusDetailsTrigger(in: win) {
              AXUIElementSetMessagingTimeout(trigger.element, 1.2)
              if AXUIElementPerformAction(trigger.element, trigger.action as CFString) == .success {
                return true
              }
              break
            }
            if attempt >= 16, let module = findFocusModuleGroup(in: win) {
              AXUIElementSetMessagingTimeout(module, 1.2)
              if AXUIElementPerformAction(module, kAXPressAction as CFString) == .success {
                return true
              }
              break
            }
          }
          usleep(5_000)
        }
        return true
      }
    }
    return openFocusSettings()
  }

  static func liveFramesByItemKey(
    forBundles bundles: Set<String>,
    ownFrame: CGRect?,
    batteryFrame: CGRect? = nil
  ) -> [String: CGRect] {
    guard !bundles.isEmpty, trusted() else { return [:] }
    var result: [String: CGRect] = [:]
    let ownID = Layout.own
    if bundles.contains(ownID), let ownFrame, ownFrame.width >= 6, ownFrame.height >= 6 {
      result[ownID] = ownFrame
    }
    if bundles.contains(Layout.batteryWidget),
      let batteryFrame, batteryFrame.width >= 6, batteryFrame.height >= 6
    {
      result[Layout.batteryWidget] = batteryFrame
    }
    let systemBundles: Set<String> = [
      "com.apple.MenuBarAgent",
      "com.apple.controlcenter",
      "com.apple.TextInputMenuAgent",
    ]
    if !bundles.isDisjoint(with: systemBundles) {
      for item in scanSystemItems(ownFrame: ownFrame, batteryFrame: batteryFrame)
      where bundles.contains(item.bundle) {
        if let f = item.frame, f.width >= 6 {
          result[item.itemKey] = f
        }
      }
    }
    for app in NSWorkspace.shared.runningApplications {
      guard let id = app.bundleIdentifier,
        bundles.contains(id),
        !app.isTerminated,
        !SystemItemInfo.isSystemOrOwn(bundle: id)
      else { continue }
      for item in scan(id, app.processIdentifier, app.localizedName ?? id) {
        if let f = item.frame, f.width >= 6 {
          result[item.itemKey] = f
        }
      }
    }
    return result
  }
}
