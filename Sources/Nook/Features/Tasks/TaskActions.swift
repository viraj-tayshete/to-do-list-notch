import SwiftUI

extension Notification.Name {
    /// Posted when the user taps the "From notes" link on a task. `object` is the `DayKey` string.
    static let nookShowNotesDay = Notification.Name("nookShowNotesDay")
}

/// Task mutations shared by the list rows and the detail view.
enum TaskActions {
    enum Reschedule { case today, tomorrow, nextWeek, none }

    static func reschedule(_ task: TaskItem, to target: Reschedule, in planner: PlannerStore) {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        var updated = task
        updated.hasTime = false
        switch target {
        case .today: updated.due = start
        case .tomorrow: updated.due = cal.date(byAdding: .day, value: 1, to: start)
        case .nextWeek: updated.due = cal.date(byAdding: .day, value: 7, to: start)
        case .none: updated.due = nil
        }
        withAnimation(Motion.navigate) { planner.update(updated) }
    }

    /// "+10 min": the finish time becomes now + `minutes`, which re-arms the drop.
    static func postpone(_ id: TaskItem.ID, minutes: Int, in planner: PlannerStore, now: Date = Date()) {
        guard var task = planner.task(id), task.isOpen else { return }
        task.due = now.addingTimeInterval(TimeInterval(minutes * 60))
        task.hasTime = true
        planner.update(task)
    }

    /// When a day is picked late at night without a time: the end of its working day, not the middle of its night.
    static let eveningHour = 18

    /// The task's finish time on another day: same time of day, or now + how long once that has passed.
    static func finish(of task: TaskItem, on day: Date, now: Date = Date(), calendar: Calendar = .current) -> Date {
        let fallback = now.addingTimeInterval(TimeInterval((task.estimateMinutes ?? QuickAdd.defaultMinutes) * 60))
        var time = calendar.dateComponents([.hour, .minute], from: task.hasTime ? task.due ?? fallback : fallback)
        if !task.hasTime, !calendar.isDate(day, inSameDayAs: now), !(6..<22).contains(time.hour ?? 0) {
            time = DateComponents(hour: eveningHour, minute: 0)
        }
        let moved = calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: day) ?? fallback
        return moved > now ? moved : fallback
    }

    static func setPriority(_ task: TaskItem, _ priority: TaskItem.Priority, in planner: PlannerStore) {
        var updated = task
        updated.priority = priority
        planner.update(updated)
    }

    static func togglePriority(_ id: TaskItem.ID, in planner: PlannerStore) {
        guard let task = planner.task(id) else { return }
        withAnimation(Motion.navigate) { setPriority(task, task.isPriority ? .none : .high, in: planner) }
    }

    static func setEstimate(_ task: TaskItem, _ minutes: Int?, in planner: PlannerStore) {
        var updated = task
        updated.estimateMinutes = minutes
        planner.update(updated)
    }

    static func rename(_ task: TaskItem, to raw: String, planner: PlannerStore, focus: FocusTimer) {
        let title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title != task.title else { return }
        var updated = task
        updated.title = title
        planner.update(updated)
        if focus.isActive, focus.taskID == task.id { focus.focus(on: updated) }
    }

    /// Starts a pomodoro on the task, or re-points the running session at it.
    static func focus(on task: TaskItem, timer: FocusTimer, settings: AppSettings) {
        if timer.isActive {
            timer.focus(on: task)
        } else {
            timer.startPomodoro(.with(id: settings.focusPresetID), label: task.title, taskID: task.id)
        }
    }

    static func focusTimeText(_ interval: TimeInterval) -> String? {
        let minutes = Int((interval / 60).rounded())
        guard minutes > 0 else { return nil }
        let h = minutes / 60, m = minutes % 60
        let text = h > 0 ? (m > 0 ? "\(h)h \(m)m" : "\(h)h") : "\(m)m"
        return "\(text) focused"
    }

    /// "Thu 22 Oct" for a `DayKey` string.
    static func dayText(_ key: String) -> String? {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: key) else { return nil }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)).replacingOccurrences(of: ",", with: "")
    }
}

/// Editor for task notes, backed by `MarkdownEditor`.
struct TaskNotesEditor: View {
    @Binding var text: String

    var body: some View {
        MarkdownEditor(text: $text, placeholder: "Notes — markdown supported")
    }
}
