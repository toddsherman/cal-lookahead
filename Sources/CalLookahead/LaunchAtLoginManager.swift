import Foundation
import ServiceManagement

enum LaunchAtLoginManager {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static var isSupportedInCurrentContext: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }

    static func toggle() {
        guard isSupportedInCurrentContext else { return }
        do {
            if isEnabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSLog("Cal Lookahead: failed to toggle Launch at Login: \(error)")
        }
    }
}
