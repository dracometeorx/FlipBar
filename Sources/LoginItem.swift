import AppKit
import ServiceManagement

enum LoginItemStatus: Equatable {
  case enabled
  case requiresApproval
  case notRegistered
  case notFound
}

enum LoginItemManager {
  static func currentStatus() -> LoginItemStatus {
    map(SMAppService.mainApp.status)
  }

  static func setEnabled(_ enabled: Bool) -> (status: LoginItemStatus, errorMessage: String?) {
    do {
      if enabled {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
      return (currentStatus(), nil)
    } catch {
      return (currentStatus(), error.localizedDescription)
    }
  }

  static func openLoginItemsSettings() {
    SMAppService.openSystemSettingsLoginItems()
  }

  private static func map(_ status: SMAppService.Status) -> LoginItemStatus {
    switch status {
    case .enabled: .enabled
    case .requiresApproval: .requiresApproval
    case .notRegistered: .notRegistered
    case .notFound: .notFound
    @unknown default: .notRegistered
    }
  }
}
