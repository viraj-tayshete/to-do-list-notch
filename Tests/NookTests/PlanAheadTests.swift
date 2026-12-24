import Foundation
import Testing
@testable import Nook

/// Planning late at night for after sleep: the day and the finish time are separate choices,
/// every hour of the day is on offer, and nothing lands at an hour nobody meant.
@Suite struct PlanAheadTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        return calendar
    }

    /// Friday 25 Dec 2026 is day 25; Saturday is 26.
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private var night: Date { at(25, 0, 11) }
    private var afternoon: Date { at(25, 15) }

    private func due(_ row: QuickAdd, _ now: Date) -> Date? {
        var row = row
        if row.title.isEmpty { row.title = "Task" }
        return row.makeTasks(now: now, calendar: calendar)[0].due
    }

    private func typed(_ text: String, now: Date, day: Date? = nil) -> Date? {
        var row = QuickAdd()
        if let day { row.setDay(day, now: now, calendar: calendar) }
        row.typeFinish(text, now: now, calendar: calendar)
        return due(row, now)
    }

    // MARK: The menu

    @Test func atMidnightTodayStillOffersOnePM() {
        let parts = QuickAdd.dayParts(on: night, after: night, calendar: calendar)
        #expect(parts.map(\.title) == ["Before 6 am", "Morning", "Afternoon", "Evening", "Night"])
        #expect(parts[2].times.contains(at(25, 13)))
        #expect(parts.flatMap(\.times).allSatisfy { $0 > night })
        #expect(parts.last?.times.last == at(25, 23, 59))
    }

    @Test func partsOfTodayThatAreOverAreGone() {
        let parts = QuickAdd.dayParts(on: afternoon, after: afternoon, calendar: calendar)
        #expect(parts.map(\.title) == ["Afternoon", "Evening", "Night"])
        #expect(parts[0].times.first == at(25, 15, 30))
        #expect(QuickAdd.dayParts(on: at(25, 0), after: at(25, 23, 59), calendar: calendar).isEmpty)
    }

    @Test func anotherDayOffersAllOfIt() {
        let times = QuickAdd.dayParts(on: at(26, 0), after: afternoon, calendar: calendar).flatMap(\.times)
        #expect(times.count == 49) // every half hour, and 11:59 pm
        #expect(times.first == at(26, 0))
    }

    @Test func theNextHourIsOfferedInQuarters() {
        #expect(QuickAdd.soon(after: night, calendar: calendar) == [at(25, 0, 15), at(25, 0, 30), at(25, 0, 45), at(25, 1)])
        #expect(QuickAdd.soon(after: at(25, 23, 50), calendar: calendar).first == at(26, 0))
    }

    // MARK: Day and time are separate

    @Test func theTimeStaysWhenTheDayChanges() {
        var row = QuickAdd()
        row.setFinish(at(25, 13), calendar: calendar)
        row.setDay(at(26, 0), now: night, calendar: calendar)
        #expect(due(row, night) == at(26, 13))
        row.setDay(night, now: night, calendar: calendar)
        #expect(due(row, night) == at(25, 13))
    }

    @Test func theDayStaysWhenTheTimeIsTyped() {
        #expect(typed("1 pm", now: night, day: at(26, 0)) == at(26, 13))
        #expect(typed("9", now: night, day: at(26, 0)) == at(26, 9))
        // One key at a time, the way it is really typed.
        var row = QuickAdd()
        for text in ["1", "11", "11 ", "11 p", "11 pm"] { row.typeFinish(text, now: afternoon, calendar: calendar) }
        #expect(due(row, afternoon) == at(25, 23))
    }

    @Test func aTypedDayMovesTheDay() {
        #expect(typed("tomorrow 1 pm", now: night) == at(26, 13))
        #expect(typed("tomorrow 1", now: night) == at(26, 13))
        #expect(typed("today 1 pm", now: night, day: at(27, 0)) == at(25, 13))
        #expect(typed("sun 4:30", now: night) == at(27, 16, 30))
    }

    @Test func howLongKeepsTheChosenDayAndTime() {
        var row = QuickAdd()
        row.setFinish(at(25, 13), calendar: calendar)
        row.setMinutes(120)
        #expect(due(row, night) == at(25, 13))
        row.followClock()
        #expect(due(row, night) == at(25, 2, 11))
    }

    @Test func aTimeInTheTitleGoesOnTheChosenDay() {
        var row = QuickAdd()
        row.setDay(at(26, 0), now: night, calendar: calendar)
        row.title = "send report 1pm"
        #expect(due(row, night) == at(26, 13))
    }

    // MARK: am or pm

    @Test func aBareTimeIsNeverInTheMiddleOfTheNight() {
        #expect(typed("1", now: night) == at(25, 13))
        #expect(typed("1:30", now: night) == at(25, 13, 30))
        #expect(typed("2", now: afternoon) == at(26, 14))
        #expect(typed("9", now: night) == at(25, 9))
        // Minutes away is really meant, and so is anything spelled out.
        #expect(typed("12:45", now: night) == at(25, 0, 45))
        #expect(typed("1 am", now: night) == at(25, 1))
        #expect(typed("01:30", now: night) == at(25, 1, 30))
        #expect(typed("13:00", now: night) == at(25, 13))
    }

    @Test func onAnotherDayABareTimeIsAWorkingHour() {
        #expect(typed("12", now: afternoon, day: at(26, 0)) == at(26, 12))
        #expect(typed("7", now: afternoon, day: at(26, 0)) == at(26, 19))
        #expect(typed("12 am", now: afternoon, day: at(26, 0)) == at(26, 0))
    }

    @Test func waysOfWritingATime() {
        for text in ["1pm", "1 PM", "1 p", "1 p.m.", "1:00 pm", "1.00 pm", "by 1pm", "at 1 pm", "13:00"] {
            #expect(typed(text, now: night) == at(25, 13), "\(text)")
        }
        for text in ["25", "13 pm", "1:75", "0 am", "later", ""] {
            var row = QuickAdd()
            row.typeFinish(text, now: night, calendar: calendar)
            #expect(row.finish == nil && row.day == nil, "\(text)")
        }
    }

    @Test func aTitleWithoutAmOrPmIsNotInTheMiddleOfTheNight() {
        var row = QuickAdd()
        row.title = "call Ana tomorrow 3:30"
        #expect(due(row, night) == at(26, 15, 30))
        row.title = "call Ana tomorrow 03:30"
        #expect(due(row, night) == at(26, 3, 30))
        row.title = "call Ana tomorrow 9:30"
        #expect(due(row, night) == at(26, 9, 30))
    }

    // MARK: A day without a time

    @Test func onlyADayPickedAtNightIsNotDueInTheNight() {
        var row = QuickAdd()
        row.setDay(at(26, 0), now: night, calendar: calendar)
        #expect(due(row, night) == at(26, 18))
        #expect(due(row, at(25, 23, 50)) == at(26, 18))
        var titled = QuickAdd()
        titled.title = "call Ana tomorrow"
        #expect(due(titled, night) == at(26, 18))
        // By day it stays the same time of day, and today is still now + how long.
        #expect(due(titled, afternoon) == at(26, 15, 20))
        row.setDay(night, now: night, calendar: calendar)
        #expect(due(row, night) == at(25, 0, 31))
    }

    // MARK: Time passing, and changing a task

    @Test func aDraftLeftOpenNeverAddsATaskThatIsAlreadyLate() {
        var row = QuickAdd()
        row.setFinish(at(25, 13), calendar: calendar)
        #expect(due(row, afternoon) == at(25, 15, 20))
        #expect(due(row, at(26, 10)) == at(26, 10, 20))
    }

    @Test func pickingTodayAfterTheTimeHasPassed() {
        var row = QuickAdd()
        row.setFinish(at(26, 9), calendar: calendar)
        row.setDay(afternoon, now: afternoon, calendar: calendar)
        #expect(due(row, afternoon) == at(25, 15, 20))
    }

    @Test func changingATaskKeepsItsDay() {
        let task = TaskItem(title: "A", due: at(26, 13), hasTime: true, estimateMinutes: 20)
        var row = QuickAdd(editing: task, calendar: calendar)
        row.typeFinish("2 pm", now: night, calendar: calendar)
        #expect(due(row, night) == at(26, 14))
    }

    @Test func renamingALateTaskLeavesItLate() {
        let task = TaskItem(title: "A", due: at(24, 21), hasTime: true, estimateMinutes: 20)
        var row = QuickAdd(editing: task, calendar: calendar)
        #expect(due(row, night) == at(24, 21))
        // A new time for it is ahead, not back on the day it was missed.
        row.typeFinish("1 pm", now: night, calendar: calendar)
        #expect(due(row, night) == at(25, 13))
    }

    @Test func changingATaskWithoutATimeDoesNotMakeItDueAtMidnight() {
        let task = TaskItem(title: "A", due: at(26, 0), hasTime: false)
        #expect(due(QuickAdd(editing: task, calendar: calendar), afternoon) == at(26, 15, 20))
    }
}
