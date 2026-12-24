import AppKit
import SwiftUI
import Testing
@testable import Nook

/// The add row's small fields, driven through the real view: what they show must be text you can edit.
@Suite(.serialized) struct AddRowFieldTests {
    private func settle() async { try? await Task.sleep(for: .milliseconds(120)) }

    private func fields(in view: NSView) -> [NSTextField] {
        (view as? NSTextField).map { $0.isEditable ? [$0] : [] } ?? view.subviews.flatMap(fields(in:))
    }

    private func field(_ index: Int, in panel: NotchPanel) -> NSTextField? {
        // Top to bottom, then left to right: the task, how long, finish by.
        let all = fields(in: panel.contentView!).sorted {
            let a = $0.convert($0.bounds, to: nil), b = $1.convert($1.bounds, to: nil)
            return abs(a.midY - b.midY) > 8 ? a.midY > b.midY : a.minX < b.minX
        }
        return all.indices.contains(index) ? all[index] : nil
    }

    @Test func theFinishTimeCanBeEditedInPlace() async throws {
        let app = AppDependencies(planner: PlannerStore(url: nil))
        app.workspace.quickAdd = QuickAdd()
        let panel = NotchPanel(rootView: app.inject(into: TodayView()).frame(width: 720, height: 340))
        panel.setFrame(NSRect(x: -5000, y: -5000, width: 720, height: 340), display: true)
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        await settle()

        let finish = try #require(field(2, in: panel))
        panel.makeFirstResponder(finish) // a tracked click ends the test process
        await settle()
        let editor = try #require(panel.fieldEditor(false, for: finish) as? NSTextView)
        #expect(!editor.string.isEmpty, "the shown time is real text")
        #expect(editor.selectedRange().length == (editor.string as NSString).length, "typing replaces it")
        #expect(app.workspace.quickAdd.finish == nil, "only looking does not pin the time")

        editor.insertText("11:59 pm", replacementRange: editor.selectedRange())
        await settle()
        let due = try #require(app.workspace.quickAdd.finish)
        #expect(Calendar.current.dateComponents([.hour, .minute], from: due) == DateComponents(hour: 23, minute: 59))
    }
}
