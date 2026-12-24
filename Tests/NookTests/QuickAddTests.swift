import Foundation
import Testing
@testable import Nook

/// The add row, moving a task to another day, and the Insights numbers.
@Suite struct QuickAddTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    private var now: Date { date("2026-03-10T15:00:00Z") }

    private func make(_ row: QuickAdd) -> TaskItem { row.makeTasks(now: now, calendar: calendar)[0] }

    @Test func finishFillsItselfIn() {
        var row = QuickAdd()
        row.title = "Prep slides"
        #expect(make(row).title == "Prep slides")
        #expect(make(row).estimateMinutes == 20)
        #expect(make(row).due == date("2026-03-10T15:20:00Z"))
        #expect(make(row).hasTime)
        row.setMinutes(45)
        #expect(make(row).due == date("2026-03-10T15:45:00Z"))
    }

    @Test func aChosenFinishTimeWins() {
        var row = QuickAdd()
        row.title = "Prep slides"
        row.setFinish(date("2026-03-11T09:00:00Z"), calendar: calendar)
        #expect(make(row).due == date("2026-03-11T09:00:00Z"))
        #expect(make(row).estimateMinutes == 20)
        row.setMinutes(30)
        #expect(make(row).due == date("2026-03-11T09:00:00Z"))
        #expect(make(row).estimateMinutes == 30)
    }

    @Test func typedShortcutsStillWork() {
        var row = QuickAdd()
        row.title = "water the plants tomorrow 6pm ~20m"
        let task = make(row)
        #expect(task.title == "water the plants")
        #expect(task.due == date("2026-03-11T18:00:00Z"))
        #expect(task.estimateMinutes == 20)
        #expect(task.hasTime)
    }

    @Test func aDayWithoutATimeStillGetsAFinishTime() {
        var row = QuickAdd()
        row.title = "call Ana tomorrow"
        #expect(make(row).due == date("2026-03-11T15:20:00Z"))
        #expect(make(row).hasTime)
        row.title = "call Ana today ~1h"
        #expect(make(row).due == date("2026-03-10T16:00:00Z"))
    }

    @Test func howLongCanBeTyped() {
        #expect(QuickAdd.minutes(from: "45") == 45)
        #expect(QuickAdd.minutes(from: "20 min") == 20)
        #expect(QuickAdd.minutes(from: "1 h") == 60)
        #expect(QuickAdd.minutes(from: "1h30") == 90)
        #expect(QuickAdd.minutes(from: "soon") == nil)
        #expect(QuickAdd.minutes(from: "") == nil)
    }

    /// The finish time after typing `text`, nil when it was not understood.
    private func typed(_ text: String) -> Date? {
        var row = QuickAdd()
        row.typeFinish(text, now: now, calendar: calendar)
        return row == QuickAdd() ? nil : row.preview(now: now, calendar: calendar).due
    }

    @Test func finishCanBeTyped() {
        func finish(_ text: String) -> Date? { typed(text) }
        #expect(finish("5:40 pm") == date("2026-03-10T17:40:00Z"))
        #expect(finish("tomorrow 9am") == date("2026-03-11T09:00:00Z"))
        // Without am or pm it means the next time the clock reads that.
        #expect(finish("5:40") == date("2026-03-10T17:40:00Z"))
        #expect(finish("17:40") == date("2026-03-10T17:40:00Z"))
        #expect(finish("6") == date("2026-03-10T18:00:00Z"))
        // Only a day: keeps the time the row already shows.
        #expect(finish("tomorrow") == date("2026-03-11T15:20:00Z"))
        #expect(finish("whenever") == nil)
    }

    @Test func aHalfTypedOrDottedTimeIsStillUnderstood() {
        func finish(_ text: String) -> Date? { typed(text) }
        #expect(finish("5:40 p") == date("2026-03-10T17:40:00Z"))
        #expect(finish("5.40 pm") == date("2026-03-10T17:40:00Z"))
        #expect(finish("5.40") == date("2026-03-10T17:40:00Z"))
        #expect(finish("9a") == date("2026-03-11T09:00:00Z"))
    }

    @Test func theFieldsOwnTextReadsBackAsTheSameTime() {
        let start = Date()
        for days in [0, 1, 3, 10] {
            let day = Calendar.current.date(byAdding: .day, value: days, to: start)!
            let due = Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: day)!
            guard due > start else { continue }
var row = QuickAdd()
            row.setDay(day, now: start)
            row.typeFinish(due.clockText, now: start)
            #expect(row.finish == due, "\(due.clockText)")
        }
    }

    @Test func emptyRowAddsNothing() {
        let planner = PlannerStore(url: nil)
        var row = QuickAdd()
        let added = row.submit(to: planner, now: now, calendar: calendar)
        #expect(!added)
        #expect(planner.tasks.isEmpty)
    }

    @Test func submitAddsAndClearsTheRow() {
        let planner = PlannerStore(url: nil)
        var row = QuickAdd()
        row.title = "Prep slides"
        let added = row.submit(to: planner, now: now, calendar: calendar)
        #expect(added)
        #expect(planner.tasks.map(\.title) == ["Prep slides"])
        #expect(row == QuickAdd())
    }

    @Test func editingSavesOntoTheSameTask() {
        let planner = PlannerStore(url: nil)
        planner.add(TaskItem(title: "Cal mom", due: date("2026-03-10T17:00:00Z"), hasTime: true, estimateMinutes: 10))
        var row = QuickAdd(editing: planner.tasks[0])
        #expect(make(row).due == date("2026-03-10T17:00:00Z"))
        row.title = "Call mom"
        let added = row.submit(to: planner, now: now, calendar: calendar)
        #expect(added)
        #expect(planner.tasks.count == 1)
        #expect(planner.tasks[0].title == "Call mom")
        #expect(planner.tasks[0].due == date("2026-03-10T17:00:00Z"))
        #expect(planner.tasks[0].estimateMinutes == 10)
    }

    // MARK: Week

    @Test func anotherDayKeepsTheTimeOfDay() {
        let task = TaskItem(title: "A", due: date("2026-03-10T09:30:00Z"), hasTime: true, estimateMinutes: 45)
        #expect(TaskActions.finish(of: task, on: date("2026-03-12T00:00:00Z"), now: now, calendar: calendar) == date("2026-03-12T09:30:00Z"))
    }

    @Test func aTimeAlreadyPassedTodayBecomesNowPlusHowLong() {
        let task = TaskItem(title: "A", due: date("2026-03-12T09:30:00Z"), hasTime: true, estimateMinutes: 45)
        #expect(TaskActions.finish(of: task, on: now, now: now, calendar: calendar) == date("2026-03-10T15:45:00Z"))
        let later = TaskItem(title: "B", due: date("2026-03-12T18:00:00Z"), hasTime: true)
        #expect(TaskActions.finish(of: later, on: now, now: now, calendar: calendar) == date("2026-03-10T18:00:00Z"))
    }

    @Test func tickedTasksKeepTheirRowForAMoment() {
        let planner = PlannerStore(url: nil)
        planner.add([TaskItem(title: "A"), TaskItem(title: "B")])
        let id = planner.tasks[0].id
        planner.toggle(id)
        #expect(planner.todayTasks(now: Date()).map(\.title) == ["B"])
        #expect(planner.todayTasks(now: Date(), keeping: [id]).map(\.title) == ["A", "B"])
    }

    @Test func theLateTaskHoldsTheSideCardUntilDone() {
        let planner = PlannerStore(url: nil)
        planner.add([
            TaskItem(title: "Next", due: date("2026-03-10T15:20:00Z"), hasTime: true),
            TaskItem(title: "Late", due: date("2026-03-10T14:48:00Z"), hasTime: true),
            TaskItem(title: "No time"),
        ])
        #expect(planner.nextDue?.title == "Late")
        planner.toggle(planner.nextDue!.id)
        #expect(planner.nextDue?.title == "Next")
    }

    // MARK: Insights

    @Test func finishedAgainstPlannedAndOnTime() {
        func task(_ due: String, done: String?) -> TaskItem {
            var task = TaskItem(title: "t", due: date(due), hasTime: true, done: done != nil)
            task.completedAt = done.map(date)
            return task
        }
        var removed = task("2026-03-10T09:00:00Z", done: nil)
        removed.archivedAt = now
        let progress = WeekProgress(tasks: [
            task("2026-03-10T10:00:00Z", done: "2026-03-10T09:50:00Z"),
            task("2026-03-10T11:00:00Z", done: "2026-03-10T11:30:00Z"),
            task("2026-03-10T12:00:00Z", done: nil),
            task("2026-03-04T12:00:00Z", done: "2026-03-04T11:00:00Z"),
            task("2026-03-03T12:00:00Z", done: "2026-03-03T11:00:00Z"), // eight days ago
            task("2026-03-11T12:00:00Z", done: nil), // tomorrow
            removed,
        ], now: now, calendar: calendar)
        #expect(progress.days.count == 7)
        #expect(progress.days.last?.planned == 3)
        #expect(progress.days.last?.finished == 2)
        #expect(progress.days.first?.finished == 1)
        #expect(progress.planned == 4)
        #expect(progress.finished == 3)
        #expect(progress.onTime == 2)
    }
}
