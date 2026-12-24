import Foundation
import Testing
@testable import Nook

/// A priority task leads its list, and stays one until it is taken off.
@Suite struct PriorityTests {
    private let now = Date()

    private func task(_ title: String, _ minutes: Double, _ priority: TaskItem.Priority = .none) -> TaskItem {
        TaskItem(title: title, due: now.addingTimeInterval(minutes * 60), hasTime: true, priority: priority)
    }

    @Test func aPriorityTaskComesFirstEvenBeforeALateOne() {
        let list = [task("Late", -30), task("Soon", 5), task("Later priority", 20, .high), task("Priority", 10, .high)]
        #expect(list.sorted(by: PlannerStore.ordering).map(\.title) == ["Priority", "Later priority", "Late", "Soon"])
    }

    @Test func togglingMovesItUpAndBackAndCanBeUndone() {
        let planner = PlannerStore(url: nil)
        planner.undoManager.groupsByEvent = false
        func step(_ body: () -> Void) {
            planner.undoManager.beginUndoGrouping()
            body()
            planner.undoManager.endUndoGrouping()
        }
        step { planner.add([task("A", -2), task("B", -1)]) }
        let b = planner.tasks[1].id
        step { TaskActions.togglePriority(b, in: planner) }
        #expect(planner.todayTasks(now: now).map(\.title) == ["B", "A"])
        planner.undoManager.undo()
        #expect(planner.todayTasks(now: now).map(\.title) == ["A", "B"])
        step { TaskActions.togglePriority(b, in: planner) }
        step { TaskActions.togglePriority(b, in: planner) }
        #expect(planner.task(b)?.priority == TaskItem.Priority.none)
    }

    @Test func theAddRowCanMakeAPriorityTask() {
        let planner = PlannerStore(url: nil)
        var row = QuickAdd()
        row.title = "Send the report"
        #expect(!row.isPriority(in: planner))
        row.togglePriority(in: planner)
        #expect(row.isPriority(in: planner))
        let added = row.submit(to: planner, now: now)
        #expect(added)
        #expect(planner.tasks[0].isPriority)
        #expect(!row.isPriority(in: planner), "the next task starts plain")
    }

    @Test func theButtonAgreesWithTheTitle() {
        let planner = PlannerStore(url: nil)
        var row = QuickAdd()
        row.title = "Send the report !high"
        #expect(row.isPriority(in: planner))
        row.togglePriority(in: planner)
        #expect(!row.makeTasks(now: now)[0].isPriority)
    }

    @Test func changingATaskKeepsOrChangesItsPriority() {
        let planner = PlannerStore(url: nil)
        planner.add(task("A", 60, .high))
        func edit(_ change: (inout QuickAdd) -> Void) {
            var row = QuickAdd(editing: planner.tasks[0])
            change(&row)
            _ = row.submit(to: planner, now: now)
        }
        #expect(QuickAdd(editing: planner.tasks[0]).isPriority(in: planner))
        edit { $0.title = "Renamed" }
        #expect(planner.tasks[0].title == "Renamed")
        #expect(planner.tasks[0].isPriority)
        edit { $0.togglePriority(in: planner) }
        #expect(!planner.tasks[0].isPriority)
        edit { $0.title = "Renamed !high" }
        #expect(planner.tasks[0].isPriority)
        // Taken off in the list while the row was open: saving a new name does not bring it back.
        edit { _ in TaskActions.togglePriority(planner.tasks[0].id, in: planner) }
        #expect(!planner.tasks[0].isPriority)
    }
}
