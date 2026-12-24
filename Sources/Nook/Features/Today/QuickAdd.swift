import Foundation

/// The add row's draft: the work, how long, which day, finish by. Every task it makes has a finish time.
/// The day and the time are separate choices: changing one keeps the other.
struct QuickAdd: Equatable {
    static let defaultMinutes = 20
    static let presets = [5, 10, 20, 30, 45, 60, 120]

    var title = ""
    /// nil: what the title says (`~20m`), else 20 min.
    private(set) var minutes: Int?
    /// The day that was picked. nil: whatever day the finish time falls on.
    private(set) var day: Date?
    /// nil: what the title says ("tomorrow 6pm"), else now + how long.
    private(set) var finish: Date?
    /// nil: what the title says (`!high`), else what the task being changed already is.
    private(set) var priority: Bool?
    /// The task being changed, when the row was opened from the list.
    private(set) var editing: TaskItem.ID?

    init() {}

    init(editing task: TaskItem, calendar: Calendar = .current) {
        title = task.title
        minutes = task.estimateMinutes
        day = task.due.map(calendar.startOfDay(for:))
        finish = task.hasTime ? task.due : nil
        editing = task.id
    }

    mutating func setMinutes(_ value: Int) { minutes = value }

    /// What the priority button shows.
    func isPriority(in planner: PlannerStore) -> Bool {
        priority ?? (preview().isPriority || planner.task(editing)?.isPriority == true)
    }

    mutating func togglePriority(in planner: PlannerStore) { priority = !isPriority(in: planner) }

    /// Moves to another day at the same time. A time that has already passed there is dropped.
    mutating func setDay(_ value: Date, now: Date = Date(), calendar: Calendar = .current) {
        day = calendar.startOfDay(for: value)
        finish = finish.flatMap { Self.time(of: $0, on: value, calendar: calendar) }.flatMap { $0 > now ? $0 : nil }
    }

    /// A time picked from the menu; it brings its own day.
    mutating func setFinish(_ value: Date, calendar: Calendar = .current) {
        finish = value
        day = calendar.startOfDay(for: value)
    }

    /// Back to now + how long.
    mutating func followClock() {
        finish = nil
        day = nil
    }

    private static func time(of date: Date, on day: Date, calendar: Calendar) -> Date? {
        let time = calendar.dateComponents([.hour, .minute], from: date)
        return calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: day)
    }

    /// The picked day, unless it is over (a draft left open overnight, a late task being changed).
    private func pickedDay(now: Date, calendar: Calendar) -> Date? {
        day.flatMap { $0 >= calendar.startOfDay(for: now) ? $0 : nil }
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
        if let priority { task.priority = priority ? .high : .none }
        let day = pickedDay(now: now, calendar: calendar)
        if let finish, finish > now || editing != nil {
            task.due = finish
        } else if day != nil || !parsed.hasTime {
            // The title's time on the picked day; without a time, now + how long.
            task.due = TaskActions.finish(of: task, on: day ?? parsed.due ?? now, now: now, calendar: calendar)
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
            if priority != nil || first.priority != .none { task.priority = first.priority }
            planner.update(task)
        } else {
            planner.add(tasks)
        }
        self = QuickAdd()
        return true
    }

    // MARK: The times on offer

    struct DayPart: Identifiable {
        let title: String
        let times: [Date]
        var id: String { title }
    }

    /// The next four quarter hours.
    static func soon(after now: Date, calendar: Calendar = .current) -> [Date] {
        let hour = calendar.dateInterval(of: .hour, for: now)?.start ?? now
        return Array((1...8).map { hour.addingTimeInterval(TimeInterval($0 * 15 * 60)) }.filter { $0 > now }.prefix(4))
    }

    /// Every half hour of `day` that is still ahead, and its last minute, by part of the day.
    static func dayParts(on day: Date, after now: Date, calendar: Calendar = .current) -> [DayPart] {
        let parts = [("Before 6 am", 0..<12), ("Morning", 12..<24), ("Afternoon", 24..<34), ("Evening", 34..<42), ("Night", 42..<48)]
        return parts.compactMap { title, halfHours in
            var clock = halfHours.map { ($0 / 2, $0 % 2 * 30) }
            if halfHours.upperBound == 48 { clock.append((23, 59)) }
            let times = clock.compactMap { hour, minute -> Date? in
                guard let time = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day), time > now,
                      calendar.component(.hour, from: time) == hour else { return nil } // skipped by a clock change
                return time
            }
            return times.isEmpty ? nil : DayPart(title: title, times: times)
        }
    }

    // MARK: Typing into the two small fields

    /// "45", "20 min", "1h30".
    static func minutes(from text: String) -> Int? {
        CaptureParser.parse("x ~\(text.trimmingCharacters(in: .whitespaces))").first?.estimateMinutes
    }

    /// "1 pm", "5:40", "tomorrow 9am", "friday". A time alone keeps the picked day; a day moves it.
    mutating func typeFinish(_ raw: String, now: Date = Date(), calendar: Calendar = .current) {
        let text = raw.trimmingCharacters(in: .whitespaces).lowercased()
            .replacingOccurrences(of: #"^(by|at)\s+"#, with: "", options: .regularExpression)
        if let clock = text.wholeMatch(of: /(\d{1,2})(?:[:.](\d{2}))?\s*(?:([ap])\.?(?:m\.?)?)?/) {
            let time = Self.time(hour: String(clock.1), minute: clock.2.map(String.init), half: clock.3.map(String.init),
                                 day: pickedDay(now: now, calendar: calendar), now: now, calendar: calendar)
            if let time { finish = time }
            return
        }
        let phrase = text
            .replacingOccurrences(of: #"(\d\s*[ap])$"#, with: "$1m", options: .regularExpression) // "tomorrow 3:30 p"
            .replacingOccurrences(of: #"^(today|tomorrow|(?:mon|tue|wed|thu|fri|sat|sun)[a-z]*)\s+(\d{1,2})$"#, with: "$1 at $2", options: .regularExpression)
            // The parser takes short day names only after "on", so that "buy sun cream" stays a title.
            .replacingOccurrences(of: #"^(mon|tue|wed|thu|fri|sat|sun)\b"#, with: "on $1", options: .regularExpression)
        guard let parsed = CaptureParser.parse("x \(phrase)", now: now, calendar: calendar).first, let due = parsed.due else { return }
        if parsed.hasTime {
            setFinish(due, calendar: calendar)
        } else {
            setDay(due, now: now, calendar: calendar)
        }
    }

    /// A typed clock time as a moment: on `day`, or the next time the clock reads that.
    /// Without am or pm it is never between 1 and 6 at night, and on a day ahead it falls between 8 am and 8 pm.
    private static func time(hour: String, minute: String?, half: String?, day: Date?, now: Date, calendar: Calendar) -> Date? {
        guard let h = Int(hour), let m = Int(minute ?? "0"), m < 60 else { return nil }
        var hours: [Int]
        let open = half == nil && (1...12).contains(h) && !hour.hasPrefix("0") // could be either half of the day
        if let half {
            guard (1...12).contains(h) else { return nil }
            hours = [h % 12 + (half == "p" ? 12 : 0)]
        } else {
            guard h < 24 else { return nil }
            hours = open ? [h % 12, h % 12 + 12].filter { !(1..<6).contains($0) } : [h]
        }
        let today = calendar.startOfDay(for: now)
        func moments(on day: Date) -> [Date] {
            hours.compactMap { calendar.date(bySettingHour: $0, minute: m, second: 0, of: day) }.filter { $0 > now }
        }
        if let day, day > today {
            if open { hours.removeAll { $0 < 8 } }
            return moments(on: day).first
        }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        return moments(on: today).first ?? moments(on: tomorrow).first
    }
}
