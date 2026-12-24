import Foundation
import Observation

@Observable
final class TaskDueWatcher {
    @ObservationIgnored var onAlert: ((NotchAlert) -> Void)?

    /// A longer silence than this between checks means the Mac slept (or the app was frozen).
    static let staleGap: TimeInterval = 120

    @ObservationIgnored private let planner: PlannerStore
    @ObservationIgnored private(set) var lastCheck: Date
    @ObservationIgnored private var ticker: Timer?
    /// Only moves when that changes what is late, so an idle notch never redraws.
    private var lateAsOf: Date

    /// Open tasks past their finish time, longest late first. Read from the saved tasks every time,
    /// so it survives sleep, quit and restart.
    var late: [TaskItem] { late(at: lateAsOf) }

    private func late(at now: Date) -> [TaskItem] {
        planner.tasks.filter { $0.isOpen && $0.isOverdue(now: now) }
            .sorted { ($0.due ?? .distantPast) < ($1.due ?? .distantPast) }
    }

    init(planner: PlannerStore, startedAt: Date = Date()) {
        self.planner = planner
        lastCheck = startedAt
        lateAsOf = startedAt
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    func check(now: Date = Date()) {
        let previous = lastCheck
        lastCheck = now
        if late(at: now) != late { lateAsOf = now }
        let due = planner.tasks.filter { task in
            guard task.isOpen, task.hasTime, let when = task.due else { return false }
            return when >= previous && when < now
        }
        guard !due.isEmpty else { return }

        // After a wake (or any long gap) don't fire one peek per stale task.
        if now.timeIntervalSince(previous) > Self.staleGap {
            if due.count == 1, let task = due.first {
                onAlert?(NotchAlert(kind: .taskDue, symbol: "bell.fill", tint: .accent, headline: task.title, detail: "Became due while you were away", taskID: task.id))
            } else {
                onAlert?(NotchAlert(kind: .taskDue, symbol: "bell.fill", tint: .accent, headline: "\(due.count) tasks became due", detail: nil))
            }
            return
        }
        for task in due {
            onAlert?(NotchAlert(kind: .taskDue, symbol: "bell.fill", tint: .accent, headline: task.title, detail: "Due now", taskID: task.id))
        }
    }
}
