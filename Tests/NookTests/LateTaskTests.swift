import Foundation
import Testing
@testable import Nook

/// When time runs out: one drop per finish time, then a strip that stays until he acts.
@Suite struct LateTaskTests {
    private struct Rig {
        let planner: PlannerStore
        let watcher: TaskDueWatcher
        let notch: NotchInteraction
        let clock: ManualClock
        let t0: Date
        let counter = Counter()

        var late: [String] { watcher.late.map(\.title) }
        var strip: String? {
            guard notch.state == .closed, case .late(let task, _) = notch.liveActivity else { return nil }
            return task.title
        }

        /// Moves the watcher to `seconds` after the start in 5 s steps, like its timer.
        func run(from: TimeInterval = 0, to seconds: TimeInterval) {
            for step in stride(from: from + 5, through: seconds, by: 5) { watcher.check(now: t0.addingTimeInterval(step)) }
        }
    }

    private final class Counter { var sounds = 0 }

    private func makeRig(_ tasks: [TaskItem] = [], planner: PlannerStore = PlannerStore(url: nil), t0: Date = Date()) -> Rig {
        planner.add(tasks)
        let clock = ManualClock()
        let settings = AppSettings(defaults: UserDefaults(suiteName: "LateTaskTests-\(UUID().uuidString)")!)
        let notch = NotchInteraction(settings: settings, focus: FocusTimer(), agenda: AgendaModel(), geometry: .placeholder, clock: clock)
        let watcher = TaskDueWatcher(planner: planner, startedAt: t0)
        notch.dueWatcher = watcher
        watcher.onAlert = { [weak notch] in notch?.enqueue($0) }
        let rig = Rig(planner: planner, watcher: watcher, notch: notch, clock: clock, t0: t0)
        notch.onFeedback = { [counter = rig.counter] _ in counter.sounds += 1 }
        return rig
    }

    private func task(_ title: String, _ due: Date) -> TaskItem {
        TaskItem(title: title, due: due, hasTime: true, estimateMinutes: 20)
    }

    private func settle() async {
        for _ in 0..<30 { await Task.yield() }
    }

    private func pass(_ duration: Duration, on rig: Rig) async {
        await settle()
        rig.clock.advance(by: duration)
        await settle()
    }

    private let far = NSPoint(x: -9_000, y: -9_000)

    private func over(_ notch: NotchInteraction, _ state: NotchState) -> NSPoint {
        let rect = notch.layout.hitRect(for: state)
        return NSPoint(x: rect.midX, y: rect.midY)
    }

    @Test func becomesLateWhileRunningThenStays() async {
        let t0 = Date()
        let rig = makeRig([task("Call mom", t0.addingTimeInterval(60))], t0: t0)
        rig.run(to: 55)
        #expect(rig.notch.state == .closed)
        #expect(rig.strip == nil)

        rig.run(from: 55, to: 65)
        #expect(rig.notch.state == .peek)
        #expect(rig.notch.peekAlert?.kind == .taskDue)
        #expect(rig.notch.peekAlert?.headline == "Call mom")
        #expect(rig.counter.sounds == 1)

        await pass(.seconds(9), on: rig)
        #expect(rig.notch.state == .peek)
        await pass(.seconds(2), on: rig)
        #expect(rig.strip == "Call mom")

        // Nothing but him makes it go away, and it never drops twice.
        rig.run(from: 65, to: 4 * 3600)
        await pass(.seconds(3600), on: rig)
        #expect(rig.strip == "Call mom")
        #expect(rig.counter.sounds == 1)
    }

    @Test func dropStaysWhileThePointerIsOnIt() async {
        let t0 = Date()
        let rig = makeRig([task("A", t0.addingTimeInterval(2))], t0: t0)
        rig.run(to: 5)
        rig.notch.mouseMoved(to: over(rig.notch, .peek))
        await pass(.seconds(60), on: rig)
        #expect(rig.notch.state == .peek)
        rig.notch.mouseMoved(to: far)
        await pass(.seconds(2), on: rig)
        #expect(rig.strip == "A")
    }

    @Test func brushingPastDoesNotCutTheDropShort() async {
        let t0 = Date()
        let rig = makeRig([task("A", t0.addingTimeInterval(2))], t0: t0)
        rig.run(to: 5)
        await settle()
        rig.notch.mouseMoved(to: over(rig.notch, .peek))
        rig.notch.mouseMoved(to: far)
        await pass(.seconds(5), on: rig)
        #expect(rig.notch.state == .peek)
        await pass(.seconds(6), on: rig)
        #expect(rig.strip == "A")
    }

    @Test func hoveringTheStripOpensTheDropAgainSilently() async {
        let t0 = Date()
        let rig = makeRig([task("A", t0.addingTimeInterval(-600))], t0: t0)
        #expect(rig.strip == "A")
        rig.notch.mouseMoved(to: over(rig.notch, .closed))
        await pass(.milliseconds(100), on: rig)
        #expect(rig.notch.state == .peek)
        #expect(rig.notch.peekAlert?.headline == "A")
        #expect(rig.counter.sounds == 0)
        rig.notch.mouseMoved(to: far)
        await pass(.seconds(2), on: rig)
        #expect(rig.strip == "A")
    }

    @Test func lateAfterSleepGivesOneDropThenTheStrip() async {
        let t0 = Date()
        let rig = makeRig([task("A", t0.addingTimeInterval(100)), task("B", t0.addingTimeInterval(200)), task("C", t0.addingTimeInterval(300))], t0: t0)
        rig.watcher.check(now: t0.addingTimeInterval(3600)) // woke up an hour later
        #expect(rig.notch.state == .peek)
        #expect(rig.notch.peekAlert?.headline == "A")
        #expect(rig.counter.sounds == 1)
        await pass(.seconds(11), on: rig)
        #expect(rig.strip == "A")
        #expect(rig.notch.liveActivity == .late(rig.watcher.late[0], more: 2))
    }

    @Test func lateSurvivesQuitAndRelaunch() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("LateTaskTests-\(UUID().uuidString)/planner.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let t0 = Date()
        let first = PlannerStore(url: url)
        first.add(task("Pay rent", t0.addingTimeInterval(-3600)))
        first.saveNow()

        let rig = makeRig(planner: PlannerStore(url: url), t0: t0)
        #expect(rig.strip == "Pay rent")
        // The drop already had its turn before quitting: only the strip comes back.
        rig.run(to: 60)
        #expect(rig.strip == "Pay rent")
        #expect(rig.counter.sounds == 0)
    }

    @Test func tenMoreMinutesRearms() async {
        let t0 = Date()
        let rig = makeRig([task("A", t0.addingTimeInterval(2))], t0: t0)
        rig.run(to: 5)
        TaskActions.postpone(rig.watcher.late[0].id, minutes: 10, in: rig.planner, now: t0.addingTimeInterval(8))
        rig.notch.dismissPeekNow()
        await pass(.milliseconds(1), on: rig)
        #expect(rig.notch.state == .closed)
        #expect(rig.strip == nil)
        #expect(rig.planner.tasks[0].due == t0.addingTimeInterval(608))

        await pass(.seconds(1), on: rig)
        rig.run(from: 5, to: 605)
        #expect(rig.notch.state == .closed)
        rig.run(from: 605, to: 610)
        #expect(rig.notch.state == .peek)
        #expect(rig.counter.sounds == 2)
    }

    @Test func severalLateShowTheLongestLateInOneDrop() async {
        let t0 = Date()
        let rig = makeRig([task("B", t0.addingTimeInterval(4)), task("A", t0.addingTimeInterval(2)), task("C", t0.addingTimeInterval(7))], t0: t0)
        rig.run(to: 10)
        #expect(rig.late == ["A", "B", "C"])
        #expect(rig.notch.peekAlert?.headline == "A")
        #expect(rig.notch.queuedAlerts.isEmpty)
        #expect(rig.counter.sounds == 1)
        await pass(.seconds(11), on: rig)
        #expect(rig.notch.liveActivity == .late(rig.watcher.late[0], more: 2))
        // No second drop is waiting behind the first.
        await pass(.seconds(5), on: rig)
        #expect(rig.notch.state == .closed)
    }

    @Test func doneClearsTheStrip() {
        let t0 = Date()
        let rig = makeRig([task("A", t0.addingTimeInterval(-600)), task("B", t0.addingTimeInterval(-60))], t0: t0)
        #expect(rig.strip == "A")
        rig.planner.toggle(rig.watcher.late[0].id)
        #expect(rig.strip == "B")
        rig.planner.toggle(rig.watcher.late[0].id)
        #expect(rig.notch.liveActivity == nil)
    }

    @Test func doneHoldsTheDropForTheStrikeThenCloses() async {
        let t0 = Date()
        let rig = makeRig([task("A", t0.addingTimeInterval(2))], t0: t0)
        rig.run(to: 5)
        rig.notch.mouseMoved(to: over(rig.notch, .peek))
        rig.planner.toggle(rig.watcher.late[0].id)
        rig.notch.finishDrop()
        await pass(.milliseconds(1100), on: rig)
        #expect(rig.notch.state == .peek)
        // Moving off the button neither shortens nor extends it.
        rig.notch.mouseMoved(to: far)
        rig.notch.mouseMoved(to: over(rig.notch, .peek))
        await pass(.milliseconds(200), on: rig)
        #expect(rig.notch.state == .closed)
        #expect(rig.notch.liveActivity == nil)
    }

    @Test func dueWhileThePanelIsOpenDropsAfterItCloses() async {
        let t0 = Date()
        let rig = makeRig([task("A", t0.addingTimeInterval(2)), task("B", t0.addingTimeInterval(3))], t0: t0)
        rig.notch.open()
        rig.run(to: 5)
        #expect(rig.notch.state == .open)
        rig.notch.close()
        await pass(.milliseconds(600), on: rig)
        #expect(rig.notch.state == .peek)
        #expect(rig.counter.sounds == 1)
    }

    @Test func dueAndDoneWhileThePanelIsOpenDropsNothing() async {
        let t0 = Date()
        let rig = makeRig([task("A", t0.addingTimeInterval(2))], t0: t0)
        rig.notch.open()
        rig.run(to: 5)
        rig.planner.toggle(rig.planner.tasks[0].id)
        rig.notch.close()
        await pass(.milliseconds(600), on: rig)
        #expect(rig.notch.state == .closed)
        #expect(rig.counter.sounds == 0)
    }

    @Test func theStripIgnoresTheLiveActivitySetting() {
        let t0 = Date()
        let planner = PlannerStore(url: nil)
        planner.add(task("A", t0.addingTimeInterval(-60)))
        let settings = AppSettings(defaults: UserDefaults(suiteName: "LateTaskTests-\(UUID().uuidString)")!)
        settings.showsLiveActivity = false
        let notch = NotchInteraction(settings: settings, focus: FocusTimer(), agenda: AgendaModel(), geometry: .placeholder, clock: ManualClock())
        let watcher = TaskDueWatcher(planner: planner, startedAt: t0)
        notch.dueWatcher = watcher
        #expect(notch.liveActivity == .late(planner.tasks[0], more: 0))
    }

    @Test func openedFromTheDockWaitsForThePointer() async {
        let rig = makeRig()
        rig.notch.open(capturing: true)
        // The pointer is still down at the Dock.
        rig.notch.mouseMoved(to: far)
        await pass(.seconds(30), on: rig)
        #expect(rig.notch.state == .open)
        rig.notch.mouseMoved(to: over(rig.notch, .open))
        rig.notch.mouseMoved(to: far)
        await pass(.seconds(1), on: rig)
        #expect(rig.notch.state == .closed)
    }

    @Test func howLateReads() {
        #expect(TaskTime.late(20) == "just now")
        #expect(TaskTime.late(12 * 60 + 30) == "12m late")
        #expect(TaskTime.late(65 * 60) == "1h 05m late")
        #expect(TaskTime.late(50 * 3600) == "2d late")
    }
}

/// The app must never cause a permission prompt.
@Suite struct ZeroPermissionTests {
    @Test func promptingFeaturesAreOffByDefault() {
        let settings = AppSettings(defaults: UserDefaults(suiteName: "ZeroPermissionTests-\(UUID().uuidString)")!)
        #expect(settings.systemNotifications == .off)
        #expect(!settings.showsAgenda)
    }

    @Test func dataLivesApartFromNook() {
        #expect(PlannerStore.defaultURL.path.hasSuffix("Application Support/JobDone/planner.json"))
    }

    @Test func onlyThreeTabs() {
        #expect(PanelArea.tabs.map(\.title) == ["Today", "Week", "Insights"])
        #expect(!GlobalAction.visible.contains(.focus))
        #expect(SettingsSection.visible == [.general, .keyboard, .data, .about])
    }
}
