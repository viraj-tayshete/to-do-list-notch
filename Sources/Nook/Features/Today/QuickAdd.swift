import Foundation

/// The add row's draft: the work, how long, finish by. Every task it makes has a finish time.
struct QuickAdd: Equatable {
    static let defaultMinutes = 20
    static let presets = [5, 10, 20, 30, 45, 60, 120]

    var title = ""
    /// nil: what the title says (`~20m`), else 20 min.
    private(set) var minutes: Int?
    /// nil: what the title says ("tomorrow 6pm"), else now + how long.
    var finish: Date?
    /// The task being changed, when the row was opened from the list.
    private(set) var editing: TaskItem.ID?

    init() {}

    init(editing task: TaskItem) {
        title = task.title
        minutes = task.estimateMinutes
        finish = task.due
        editing = task.id
    }

    /// Picking how long fills the finish time in again.
    mutating func setMinutes(_ value: Int) {
        minutes = value
        finish = nil
    }

    // MARK: Draft -> tasks

    func makeTasks(now: Date = Date(), calendar: Calendar = .current) -> [TaskItem] {
        CaptureParser.parse(title, now: now, calendar: calendar).map { resolve($0, now: now, calendar: calendar) }
    }

    /// What the row would add right now; also fills in the two fields while the title is empty.
    func preview(now: Date = Date(), calendar: Calendar = .current) -> TaskItem {
        makeTasks(now: now, calendar: calendar).first ?? resolve(TaskItem(title: ""), now: now, calendar: calendar)
    }

    private func resolve(_ parsed: TaskItem, now: Date, calendar: Calendar) -> TaskItem {
        var task = parsed
        task.estimateMinutes = minutes ?? parsed.estimateMinutes ?? Self.defaultMinutes
        if let finish {
            task.due = finish
        } else if !parsed.hasTime {
            // Only a day, or nothing: now + how long, on that day.
            task.due = TaskActions.finish(of: task, on: parsed.due ?? now, now: now, calendar: calendar)
        }
        task.hasTime = true
        return task
    }

    /// Adds the task (or saves the one being edited) and clears the row. False when there is nothing to add.
    mutating func submit(to planner: PlannerStore, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        let tasks = makeTasks(now: now, calendar: calendar)
        guard let first = tasks.first else { return false }
        if var task = planner.task(editing) {
            task.title = first.title
            task.due = first.due
            task.hasTime = true
            task.estimateMinutes = first.estimateMinutes
            planner.update(task)
        } else {
            planner.add(tasks)
        }
        self = QuickAdd()
        return true
    }

    // MARK: Typing into the two small fields

    /// "45", "20 min", "1h30".
    static func minutes(from text: String) -> Int? {
        CaptureParser.parse("x ~\(text.trimmingCharacters(in: .whitespaces))").first?.estimateMinutes
    }

    /// "5:40 pm", "tomorrow 9am", "friday". A bare "5:40" is the next time the clock reads that.
    func finish(from text: String, now: Date = Date(), calendar: Calendar = .current) -> Date? {
        let text = text.trimmingCharacters(in: .whitespaces)
        let bare = text.range(of: #"^\d{1,2}(:\d{2})?$"#, options: .regularExpression) != nil
        let typed = bare && !text.contains(":") ? "x at \(text)" : "x \(text)"
        guard let parsed = CaptureParser.parse(typed, now: now, calendar: calendar).first, let due = parsed.due else { return nil }
        guard parsed.hasTime else { return TaskActions.finish(of: preview(now: now, calendar: calendar), on: due, now: now, calendar: calendar) }
        let halfDayEarlier = due.addingTimeInterval(-12 * 3600)
        return bare && halfDayEarlier > now ? halfDayEarlier : due
    }
}
