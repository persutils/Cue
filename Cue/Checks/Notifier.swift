import Foundation
import UserNotifications

/// Posts one notification per finding and routes its Download and Mark Done actions back to the checker.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    weak var checker: Checker?
    private let center = UNUserNotificationCenter.current()

    nonisolated private static let findingCategory = "finding"
    nonisolated private static let upgradeCategory = "upgrade"
    nonisolated private static let downloadAction = "download"
    nonisolated private static let doneAction = "done"
    nonisolated private static let upgradePrefix = "upgrade:"

    override init() {
        super.init()
        // Set at launch so an action tapped while Cue wasn't running still arrives.
        center.delegate = self
        let download = UNNotificationAction(identifier: Self.downloadAction, title: "Download")
        let done = UNNotificationAction(identifier: Self.doneAction, title: "Mark Done")
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.findingCategory, actions: [download, done], intentIdentifiers: []),
            UNNotificationCategory(identifier: Self.upgradeCategory, actions: [download], intentIdentifiers: []),
        ])
    }

    func authorize() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func post(_ finding: Finding, upgrade: Bool = false) {
        let content = UNMutableNotificationContent()
        content.title = upgrade ? "1080p Available" : "Available Now"
        content.body = "\(finding.title) · \(finding.release.summary)"
        content.categoryIdentifier = upgrade ? Self.upgradeCategory : Self.findingCategory
        content.userInfo = [
            "magnet": finding.release.magnet.absoluteString,
            "episodes": finding.episodes,
            "quality": finding.release.quality?.rawValue ?? -1,
        ]
        let id = upgrade ? Self.upgradePrefix + finding.id : finding.id
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    func remove(_ id: String) {
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }

    // Shown even while a Cue window is frontmost.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let action = response.actionIdentifier
        let request = response.notification.request
        let id = String(request.identifier.trimmingPrefix(Self.upgradePrefix))
        let info = request.content.userInfo
        let magnet = info["magnet"] as? String
        let episodes = info["episodes"] as? [String] ?? []
        let quality = info["quality"] as? Int ?? -1
        await MainActor.run {
            switch action {
            case Self.downloadAction:
                // The link was stored by Cue, but check it again before handing it to another app.
                guard let link = Magnet.validated(magnet) else { return }
                checker?.download(id: id, magnet: link, quality: Quality(rawValue: quality))
            case Self.doneAction:
                checker?.markDone(id, episodes: episodes)
            default:
                break
            }
        }
    }
}

extension Candidate {
    var summary: String {
        [quality?.label, sizeBytes > 0 ? sizeBytes.formatted(.byteCount(style: .file)) : nil]
            .compactMap(\.self).joined(separator: " · ")
    }
}
