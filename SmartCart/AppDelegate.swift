// Issue #295: reicht Gerätetoken und Weckruf (Schlüssel restock) an PushWakeUp durch; der CloudKit-Zweig bleibt unverändert.
import UIKit
import CloudKit

extension Notification.Name {
    static let quickAddRequested = Notification.Name("com.smartcart.quickAddRequested")
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        // Silent push only (content-available) — no user-facing permission prompt needed,
        // used exclusively to know when a shared list changed on another member's device.
        application.registerForRemoteNotifications()
        #if DEBUG
        scheduleDebugWake(application)
        #endif

        if let item = launchOptions?[.shortcutItem] as? UIApplicationShortcutItem,
           item.type == "com.smartcart.quickadd" {
            QuickActionState.shared.triggerQuickAdd = true
            // Return false to prevent performActionFor from being called again
            return false
        }
        return true
    }

    /// Confirms the device actually registered with APNs — previously unobservable (no logging
    /// existed on either outcome), which made a real-device sync-delay report impossible to
    /// diagnose beyond "it's slow, don't know why". Purely additive: no control flow changes.
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        print("[AppDelegate] push registration succeeded, token length: \(deviceToken.count)")
        guard let push = PushWakeUp.current else { return }
        Task { _ = await push.didReceive(token: deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("[AppDelegate] push registration FAILED: \(error)")
    }

    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        if let push = PushWakeUp.current, PushWakeUp.isWake(userInfo) {
            Task { completionHandler(await push.handle(isWake: true).fetchResult) }
            return
        }
        guard let notification = CKNotification(fromRemoteNotificationDictionary: userInfo) as? CKQueryNotification,
              let recordID = notification.recordID else {
            print("[AppDelegate] received remote notification but couldn't parse it as a CKQueryNotification with a recordID")
            completionHandler(.noData)
            return
        }
        Task {
            await SyncCoordinator.shared.pullStore(shareID: recordID.recordName)
            completionHandler(.newData)
        }
    }

    // Fallback for older iOS / non-scene paths
    func application(
        _ application: UIApplication,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        if shortcutItem.type == "com.smartcart.quickadd" {
            NotificationCenter.default.post(name: .quickAddRequested, object: nil)
        }
        completionHandler(true)
    }

    // iOS 13+ scene lifecycle: route shortcut items to SceneDelegate
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        // Handle shortcut items that trigger a new scene connection
        if let item = options.shortcutItem, item.type == "com.smartcart.quickadd" {
            QuickActionState.shared.triggerQuickAdd = true
        }
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = SceneDelegate.self
        return config
    }
}

#if DEBUG
extension AppDelegate {
    /// Nur Debug (#295): nach n Sekunden einmal derselbe Weg wie eine stille Mitteilung (simctl push scheitert an 1401).
    func scheduleDebugWake(_ application: UIApplication) {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-claudeDebugWakeAfterSeconds"), index + 1 < arguments.count,
              let seconds = Double(arguments[index + 1]), seconds >= 0 else { return }
        let task = application.beginBackgroundTask() // Hintergrund-Frist, sonst suspendiert iOS die App und der Timer steht
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            let payload: [AnyHashable: Any] = ["aps": ["content-available": 1], "restock": ["v": 1]]
            self.application(application, didReceiveRemoteNotification: payload) { result in
                print("[AppDelegate] debug wake-up completed: \(result.rawValue)")
                application.endBackgroundTask(task)
            }
        }
    }
}
#endif

// Handles warm-launch shortcut items in the iOS 13+ scene-based lifecycle.
// UIApplicationDelegate.performActionFor is not reliably called in SwiftUI lifecycle apps;
// the scene delegate method is the authoritative path for foreground/background app state.
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        if shortcutItem.type == "com.smartcart.quickadd" {
            NotificationCenter.default.post(name: .quickAddRequested, object: nil)
        }
        completionHandler(true)
    }
}
