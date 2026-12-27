import AppKit
import Foundation
import Intents

enum FocusPermissionState: Equatable {
  case notDetermined
  case authorized
  case denied
}

struct FocusProbeResult: Equatable {
  let info: FocusInfo
  let focusStatusAuth: FocusPermissionState
  let fullDiskAccessGranted: Bool
  let activeTier: String
}

enum FocusDetector {
  private static var dbDirectory: URL {
    FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Library/DoNotDisturb/DB", isDirectory: true)
  }

  static func focusStatusAuthorization() -> FocusPermissionState {
    switch INFocusStatusCenter.default.authorizationStatus {
    case .authorized:
      return .authorized
    case .notDetermined:
      return .notDetermined
    case .denied, .restricted:
      return .denied
    @unknown default:
      return .denied
    }
  }

  static func requestFocusStatusAuthorization(
    completion: @escaping @Sendable (FocusPermissionState) -> Void
  ) {
    let current = focusStatusAuthorization()
    if current == .denied {
      if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Focus")
      {
        NSWorkspace.shared.open(url)
      }
      DispatchQueue.main.async {
        completion(.denied)
      }
      return
    }
    INFocusStatusCenter.default.requestAuthorization { status in
      let mapped: FocusPermissionState
      switch status {
      case .authorized:
        mapped = .authorized
      case .notDetermined:
        mapped = .notDetermined
      case .denied, .restricted:
        mapped = .denied
      @unknown default:
        mapped = .denied
      }
      DispatchQueue.main.async {
        completion(mapped)
      }
    }
  }

  static func openFullDiskAccessSettings() {
    if let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
    {
      NSWorkspace.shared.open(url)
    }
  }

  static func probe() -> FocusProbeResult {
    let assertionsURL = dbDirectory.appendingPathComponent("Assertions.json")
    let configurationsURL = dbDirectory.appendingPathComponent("ModeConfigurations.json")
    let assertionsData = try? Data(contentsOf: assertionsURL)
    let configurationsData = try? Data(contentsOf: configurationsURL)
    let fdaGranted = (assertionsData != nil || configurationsData != nil)

    let auth = focusStatusAuthorization()
    let inFocused = (auth == .authorized) && (INFocusStatusCenter.default.focusStatus.isFocused == true)

    if fdaGranted {
      let parsed = FocusDatabaseParser.parse(
        assertionsData: assertionsData,
        configurationsData: configurationsData,
        fallbackIsFocused: inFocused
      )
      if parsed.isActive {
        return FocusProbeResult(
          info: parsed,
          focusStatusAuth: auth,
          fullDiskAccessGranted: true,
          activeTier: "精准识别（完全磁盘访问）"
        )
      }
      let axInfo = MenuAccess.scanFocus()
      if axInfo.isActive {
        return FocusProbeResult(
          info: axInfo,
          focusStatusAuth: auth,
          fullDiskAccessGranted: true,
          activeTier: "辅助功能回退"
        )
      }
      return FocusProbeResult(
        info: .inactive,
        focusStatusAuth: auth,
        fullDiskAccessGranted: true,
        activeTier: "精准识别（完全磁盘访问）"
      )
    }

    if auth == .authorized {
      if inFocused {
        return FocusProbeResult(
          info: FocusInfo(isActive: true, modeName: "专注模式", symbolName: "moon.fill"),
          focusStatusAuth: auth,
          fullDiskAccessGranted: false,
          activeTier: "基础识别（系统专注状态）"
        )
      }
      let axInfo = MenuAccess.scanFocus()
      if axInfo.isActive {
        return FocusProbeResult(
          info: axInfo,
          focusStatusAuth: auth,
          fullDiskAccessGranted: false,
          activeTier: "辅助功能回退"
        )
      }
      return FocusProbeResult(
        info: .inactive,
        focusStatusAuth: auth,
        fullDiskAccessGranted: false,
        activeTier: "基础识别（系统专注状态）"
      )
    }

    let axInfo = MenuAccess.scanFocus()
    if axInfo.isActive {
      return FocusProbeResult(
        info: axInfo,
        focusStatusAuth: auth,
        fullDiskAccessGranted: false,
        activeTier: "辅助功能回退"
      )
    }
    return FocusProbeResult(
      info: .inactive,
      focusStatusAuth: auth,
      fullDiskAccessGranted: false,
      activeTier: "未授权"
    )
  }
}
