import Foundation
import Observation
import UserNotifications

/// One countdown that buzzes the band when it ends. While it runs, silent
/// audio keeps the app alive so it can buzz directly, locked or not. If iOS
/// suspends the app anyway, the notification scheduled
/// for the same moment fires instead, and a Shortcuts notification automation
/// on AirBuzz can run Buzz My Air.
@MainActor @Observable
final class BuzzTimer {
    static let shared = BuzzTimer()
    private static let endKey = "timerEnd"
    private static let totalKey = "timerTotal"
    private static let noteID = "com.tavi.airbuzz.timer"
    /// The notification trails the deadline so a live app can withdraw it first.
    private static let grace: TimeInterval = 1.5
    /// A buzz this long after the deadline is no longer useful.
    private static let stale: TimeInterval = 30

    private(set) var end: Date?
    private(set) var total: TimeInterval = 0
    private(set) var finished = false
    private var task: Task<Void, Never>?

    var running: Bool { end != nil }

    private init() {
        let saved = UserDefaults.standard.double(forKey: Self.endKey)
        guard saved > Date().timeIntervalSince1970 else { return }
        end = Date(timeIntervalSince1970: saved)
        total = UserDefaults.standard.double(forKey: Self.totalKey)
        KeepAlive.shared.start()
        wait()
    }

    func remaining(at now: Date) -> TimeInterval {
        max(0, end?.timeIntervalSince(now) ?? 0)
    }

    static func label(_ seconds: TimeInterval) -> String {
        let whole = Int(seconds.rounded(.up))
        return "\(whole / 60):" + (whole % 60 < 10 ? "0" : "") + "\(whole % 60)"
    }

    func start(minutes: Int) {
        guard minutes > 0 else { return }
        cancel()
        let duration = TimeInterval(minutes) * 60
        let deadline = Date().addingTimeInterval(duration)
        end = deadline
        total = duration
        finished = false
        UserDefaults.standard.set(deadline.timeIntervalSince1970, forKey: Self.endKey)
        UserDefaults.standard.set(duration, forKey: Self.totalKey)
        Task { await Self.schedule(after: duration + Self.grace) }
        KeepAlive.shared.start()
        wait()
    }

    func cancel() {
        task?.cancel()
        task = nil
        clear()
        KeepAlive.shared.stop()
        finished = false
    }

    func acknowledge() { finished = false }

    private func clear() {
        end = nil
        UserDefaults.standard.removeObject(forKey: Self.endKey)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.noteID])
    }

    private func wait() {
        guard let deadline = end else { return }
        task = Task {
            // A plain sleep may wake seconds late, so ask for a tight one and recheck.
            while deadline.timeIntervalSinceNow > 0, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(deadline.timeIntervalSinceNow), tolerance: .milliseconds(50))
            }
            guard !Task.isCancelled else { return }
            // Waking much later means the app was suspended and the moment has passed.
            let late = Date().timeIntervalSince(deadline) > Self.stale
            clear()
            finished = true
            task = nil
            if !late { _ = try? await AirLink.shared.buzz(.saved) }
            if end == nil { KeepAlive.shared.stop() }
        }
    }

    private static func schedule(after seconds: TimeInterval) async {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        let content = UNMutableNotificationContent()
        content.title = "Timer finished"
        content.body = "Time is up."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: noteID, content: content, trigger: trigger))
    }
}
