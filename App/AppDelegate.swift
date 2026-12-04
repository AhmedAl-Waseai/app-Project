import Foundation
import UserNotifications

extension Notification.Name {
    static let habitReminderTapped = Notification.Name("habitReminderTapped")
    static let habitReminderCompleted = Notification.Name("habitReminderCompleted")
}

private func handleHabitNotificationResponse(_ response: UNNotificationResponse) {
    let info = response.notification.request.content.userInfo
    guard let rawID = info["habitID"] as? String,
          let habitID = UUID(uuidString: rawID) else { return }
    let habitName = (info["habitName"] as? String) ?? response.notification.request.content.title

    switch response.actionIdentifier {
    case HabitReminder.actionComplete:
        DispatchQueue.main.async {
            NotificationCenter.default.post(
                name: .habitReminderCompleted,
                object: nil,
                userInfo: ["habitID": rawID]
            )
        }
    case HabitReminder.actionSnooze15:
        Task { @MainActor in
            await HabitReminder.scheduleSnooze(habitID: habitID, habitName: habitName, delayMinutes: 15)
        }
    case HabitReminder.actionSnooze60:
        Task { @MainActor in
            await HabitReminder.scheduleSnooze(habitID: habitID, habitName: habitName, delayMinutes: 60)
        }
    default:
        DispatchQueue.main.async {
            NotificationCenter.default.post(
                name: .habitReminderTapped,
                object: nil,
                userInfo: ["habitID": rawID]
            )
        }
    }
}

#if os(iOS)
import UIKit

/// Presents reminders while the app is open and forwards taps/actions to SwiftUI navigation.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Task { @MainActor in HabitReminder.registerCategories() }
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        handleHabitNotificationResponse(response)
        completionHandler()
    }
}

#elseif os(macOS)
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        Task { @MainActor in HabitReminder.registerCategories() }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        handleHabitNotificationResponse(response)
        completionHandler()
    }
}
#endif
