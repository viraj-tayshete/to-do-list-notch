import SwiftUI

/// Today's tasks on a large sheet, the next one due on a note beside it.
struct TodayView: View {
    @Environment(PlannerStore.self) private var planner
    @Environment(WorkspaceState.self) private var workspace
    @LocalState private var showsDone = false

    var body: some View {
        HStack(spacing: 10) {
            TimelineView(.periodic(from: .now, by: 5)) { context in
                card(now: context.date)
            }
            NextCard().frame(width: NextCard.width)
        }
    }

    private func card(now: Date) -> some View {
        let open = planner.todayTasks(now: now, keeping: workspace.finishing)
        let done = planner.doneTasks(limit: .max).filter { Calendar.current.isDate($0.completedAt ?? .distantPast, inSameDayAs: now) }
        return PaperCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 2) {
                    Text("Today").font(PaperType.title)
                    Spacer(minLength: 0)
                    OvalTab("To do \(open.count { !$0.done })", selected: !showsDone) { showsDone = false }
                    OvalTab("Done \(done.count)", selected: showsDone) { showsDone = true }
                }
                list(showsDone ? done : open, now: now)
                    // On the list, so it stays clear of the add row however tall that grows.
                    .overlay(alignment: .bottom) {
                        if let toast = workspace.toaster.toast {
                            UndoToastView(toast: toast) { workspace.toaster.undo(planner.undoManager) }
                                .id(toast.id)
                                .frame(maxWidth: 320)
                                .padding(.bottom, 4)
                        }
                    }
                DashedLine()
                AddRow()
            }
        }
        .onAppear { workspace.toaster.observe(planner.undoManager) }
    }

    @ViewBuilder
    private func list(_ tasks: [TaskItem], now: Date) -> some View {
        if tasks.isEmpty {
            Text(showsDone ? "Nothing finished yet today." : "Nothing promised today.")
                .font(PaperType.body)
                .foregroundStyle(Color.inkSoft)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(tasks) { task in
                        VStack(spacing: 0) {
                            if task.id != tasks.first?.id { DashedLine() }
                            TaskLine(task: task, now: now)
                        }
                        .transition(.opacity)
                    }
                }
                .animation(Motion.navigate, value: tasks.map(\.id))
            }
            .frame(maxHeight: .infinity)
        }
    }
}

/// One task: tick, name, when. Clicking the name puts it in the add row to change it.
private struct TaskLine: View {
    let task: TaskItem
    let now: Date
    @Environment(PlannerStore.self) private var planner
    @Environment(WorkspaceState.self) private var workspace
    @LocalState private var hovering = false

    var body: some View {
        let late = task.isOpen && task.isOverdue(now: now)
        let justDone = workspace.finishing.contains(task.id)
        let priority = task.isPriority && (!task.done || justDone)
        HStack(spacing: 10) {
            TickBox(done: task.done) { workspace.tick(task.id, in: planner) }
            if priority { PriorityDot().padding(.trailing, -3) }
            Text(task.title)
                .font(priority ? PaperType.bodyBold : PaperType.body)
                .foregroundStyle(task.done && !justDone ? Color.inkSoft : Color.ink)
                .lineLimit(1)
                .struck(task.done, color: justDone ? .late : .inkSoft, width: justDone ? 1.8 : 1)
                .contentShape(Rectangle())
                .onTapGesture { if !task.done { workspace.quickAdd = QuickAdd(editing: task) } }
                .help(task.title)
            Spacer(minLength: 8)
            if hovering, !task.done {
                PriorityFlag(on: task.isPriority) { TaskActions.togglePriority(task.id, in: planner) }
                Button {
                    withAnimation(Motion.navigate) { planner.archive(task.id) }
                    workspace.toaster.show("Removed", task.title, symbol: "trash")
                } label: {
                    Image(systemName: "trash").font(PaperType.small).foregroundStyle(Color.inkSoft).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove")
                .help("Remove (⌘Z to undo)")
            }
            if late {
                Text(TaskTime.late(now.timeIntervalSince(task.due ?? now)))
                    .font(PaperType.small).monospacedDigit()
                    .foregroundStyle(Color.late)
                Button { TaskActions.postpone(task.id, minutes: 10, in: planner) } label: {
                    Text("+10 min")
                        .font(PaperType.small)
                        .padding(.horizontal, 9)
                        .frame(height: 20)
                        .overlay(OvalOutline().fill(Color.ink.opacity(0.35)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            } else if let due = task.due, task.hasTime {
                Text(due.clockText)
                    .font(PaperType.small).monospacedDigit()
                    .foregroundStyle(Color.inkSoft)
            }
        }
        .frame(height: 36)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .contextMenu {
            if !task.done {
                Button(PriorityFlag.label(on: task.isPriority)) { TaskActions.togglePriority(task.id, in: planner) }
            }
        }
    }
}

// MARK: - Next due

/// The next task due with a live countdown. Late tasks come up only when nothing else is ahead.
private struct NextCard: View {
    static let width: CGFloat = 200
    @Environment(PlannerStore.self) private var planner
    @Environment(WorkspaceState.self) private var workspace
    /// The task just ticked here keeps the note until its strike has been seen.
    @LocalState private var ticked: UUID?

    var body: some View {
        PaperCard(fill: .noteYellow) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                if let task = shown(), let due = task.due {
                    content(task, due: due, now: context.date)
                } else {
                    Text("Nothing due.").font(PaperType.body).foregroundStyle(Color.inkSoft)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private func shown() -> TaskItem? {
        if let ticked, workspace.finishing.contains(ticked) { return planner.task(ticked) }
        return planner.nextDue
    }

    private func content(_ task: TaskItem, due: Date, now: Date) -> some View {
        let left = due.timeIntervalSince(now)
        return VStack(alignment: .leading, spacing: 6) {
            Text(left >= 0 ? "Next due" : "Late").font(PaperType.small).foregroundStyle(Color.inkSoft)
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                if task.isPriority { PriorityDot().alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 6 } }
                StruckTitle(title: task.title, done: task.done, font: PaperType.titleFont,
                            width: Self.width - 32 - (task.isPriority ? PriorityDot.size + 7 : 0), limit: 4, strike: 2.2)
            }
            Spacer(minLength: 0)
            Text(left >= 0 ? "\(Self.countdown(left)) left" : TaskTime.late(-left))
                .font(.system(size: 20, weight: .medium)).monospacedDigit()
                .foregroundStyle(left >= 0 ? Color.ink : Color.late)
                .contentTransition(.identity)
            Text("\(left >= 0 ? "by" : "due") \(Calendar.current.isDate(due, inSameDayAs: now) ? due.clockText : due.finishText(now: now))")
                .font(PaperType.small).monospacedDigit().foregroundStyle(Color.inkSoft)
                .padding(.bottom, 8)
            InkButton("Done") {
                ticked = task.id
                workspace.tick(task.id, in: planner)
            }
            .disabled(task.done)
        }
        .id(task.id)
    }

    /// "19:42", "3h 05m", "2 days".
    static func countdown(_ interval: TimeInterval) -> String {
        let seconds = Int(interval.rounded(.up))
        if seconds < 3600 { return String(format: "%d:%02d", seconds / 60, seconds % 60) }
        if seconds < 86_400 { return TaskTime.text((interval / 60).rounded(.down) * 60) }
        return seconds < 2 * 86_400 ? "1 day" : "\(seconds / 86_400) days"
    }
}

extension Date {
    /// "5:40 pm"
    var clockText: String { formatted(date: .omitted, time: .shortened).lowercased() }

    /// "Today 5:40 pm", "Tomorrow 9:00 am", "Fri 9:00 am", "2 Jan 9:00 am"
    func finishText(now: Date, calendar: Calendar = .current) -> String {
        "\(dayText(now: now, calendar: calendar)) \(clockText)"
    }

    func dayText(now: Date, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: self)).day ?? 0
        return switch days {
        case 0: "Today"
        case 1: "Tomorrow"
        case 2...6: formatted(.dateTime.weekday(.abbreviated))
        default: formatted(.dateTime.day().month(.abbreviated))
        }
    }

    /// "Today, Fri 25 Dec": past midnight "today" and "tomorrow" alone are easy to mix up.
    func dayMenuText(now: Date) -> String {
        let date = "\(formatted(.dateTime.weekday(.abbreviated))) \(formatted(.dateTime.day().month(.abbreviated)))"
        let name = dayText(now: now)
        return name == "Today" || name == "Tomorrow" ? "\(name), \(date)" : date
    }
}

// MARK: - Add row

/// [ What needs doing?                            ]
/// [ 20 min ] [ Today ] [ by 5:40 pm ] [ Priority ]  ( Add )
///
/// The text has the full width and grows to three lines before it scrolls.
private struct AddRow: View {
    private enum Field { case title, length, finish }

    @Environment(PlannerStore.self) private var planner
    @Environment(NotchInteraction.self) private var notch
    @Environment(WorkspaceState.self) private var workspace
    @FocusState private var field: Field?
    /// The text of the small field being edited. It starts as the filled-in value, selected, so typing replaces it.
    @LocalState private var lengthText = ""
    @LocalState private var finishText = ""

    var body: some View {
        @Bindable var workspace = workspace
        TimelineView(.periodic(from: .now, by: 5)) { context in
            let now = context.date
            let preview = workspace.quickAdd.preview(now: now)
            let due = preview.due ?? now
            VStack(spacing: 8) {
                TextField("", text: $workspace.quickAdd.title, prompt: Text("What needs doing?").foregroundStyle(Color.inkSoft), axis: .vertical)
                    .lineLimit(1...3)
                    .focused($field, equals: .title)
                    .font(PaperType.body)
                    .padding(.vertical, 10)
                    .modifier(FieldBox(active: field == .title, height: nil))
                    // The padding around the text is part of the box: clicking it starts typing too.
                    .onTapGesture { field = .title }
                    .accessibilityLabel("What needs doing?")
                HStack(spacing: 6) {
                    HStack(spacing: 2) {
                        small(typedLength, .length, value: Self.lengthText(preview.estimateMinutes ?? 0), label: "How long")
                        menu("How long") {
                            ForEach(QuickAdd.presets, id: \.self) { minutes in
                                Button(Self.lengthText(minutes)) { setLength(minutes) }
                            }
                        }
                    }
                    .modifier(FieldBox(active: field == .length))
                    .frame(width: 78)
                    dayMenu(due, now: now)
                    HStack(spacing: 3) {
                        Text("by").foregroundStyle(Color.inkSoft)
                        small(typedFinish, .finish, value: due.clockText, label: "Finish by")
                        // What a half-typed "1" stands for.
                        if field == .finish, finishText.count < 6, finishText != due.clockText {
                            Text(due.clockText).monospacedDigit().foregroundStyle(Color.inkSoft).fixedSize()
                        }
                        menu("Finish at") { finishItems(preview, due: due, now: now) }
                    }
                    .font(PaperType.small)
                    .modifier(FieldBox(active: field == .finish))
                    .frame(width: 128)
                    priorityButton
                    Spacer(minLength: 0)
                    InkButton(workspace.quickAdd.editing == nil ? "Add" : "Save", action: submit)
                }
            }
            .textFieldStyle(.plain)
            .foregroundStyle(Color.ink)
        }
        .onSubmit(submit)
        .onChange(of: field) {
            fillFields()
            if field == .length || field == .finish { selectAll() }
            updateTyping()
        }
        .onChange(of: workspace.quickAdd) { updateTyping() }
        .onChange(of: workspace.quickAdd.editing) { if workspace.quickAdd.editing != nil { focusTitle() } }
        .onAppear {
            workspace.seenCaptureRequest = notch.captureRequest
            if notch.takePendingCapture() { focusTitle() }
        }
        .onChange(of: notch.captureRequest) { focusTitle() }
        .onDisappear { notch.isTyping = false }
    }

    private func small(_ text: Binding<String>, _ id: Field, value: String, label: String) -> some View {
        // Until it is clicked the value is drawn behind the field, where it can follow the clock.
        TextField("", text: text)
            .focused($field, equals: id)
            .background(alignment: .leading) { if field != id { Text(value).lineLimit(1).fixedSize() } }
            .font(PaperType.small)
            .monospacedDigit()
            .accessibilityLabel(label)
            .accessibilityValue(value)
    }

    private var priorityButton: some View {
        let on = workspace.quickAdd.isPriority(in: planner)
        return Button { workspace.quickAdd.togglePriority(in: planner) } label: {
            HStack(spacing: 5) {
                if on { PriorityDot() } else { Circle().strokeBorder(Color.inkSoft, lineWidth: 1).frame(width: PriorityDot.size, height: PriorityDot.size) }
                Text("Priority").foregroundStyle(on ? Color.ink : Color.inkSoft).fixedSize()
            }
            .font(PaperType.small)
            .modifier(FieldBox(active: on))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Priority")
        .accessibilityAddTraits(on ? .isSelected : [])
        .help(PriorityFlag.label(on: on))
    }

    /// Which day. The whole box opens the menu.
    private func dayMenu(_ due: Date, now: Date) -> some View {
        Menu {
            ForEach(0..<7, id: \.self) { dayButton($0, now: now) }
            Menu("Next week") {
                ForEach(7..<14, id: \.self) { dayButton($0, now: now) }
            }
        } label: {
            HStack(spacing: 3) {
                Text(due.dayText(now: now)).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").foregroundStyle(Color.inkSoft)
            }
            .font(PaperType.small)
            .modifier(FieldBox(active: false))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .frame(width: 100)
        .accessibilityLabel("Day")
        .accessibilityValue(due.dayText(now: now))
    }

    private func dayButton(_ offset: Int, now: Date) -> some View {
        let day = Calendar.current.date(byAdding: .day, value: offset, to: now) ?? now
        return Button(day.dayMenuText(now: now)) {
            workspace.quickAdd.setDay(day)
            fillFields()
        }
    }

    /// The next hour in quarters when the day is today, then the rest of the shown day.
    @ViewBuilder
    private func finishItems(_ preview: TaskItem, due: Date, now: Date) -> some View {
        if workspace.quickAdd.day == nil || Calendar.current.isDate(due, inSameDayAs: now) {
            Button("In \(Self.lengthText(preview.estimateMinutes ?? QuickAdd.defaultMinutes))") {
                workspace.quickAdd.followClock()
                fillFields()
            }
            ForEach(QuickAdd.soon(after: now), id: \.self) { time in
                Button(Calendar.current.isDate(time, inSameDayAs: due) ? time.clockText : time.finishText(now: now)) { setFinish(time) }
            }
            Divider()
        }
        ForEach(QuickAdd.dayParts(on: due, after: now)) { part in
            Menu("\(part.title)  (\(part.times[0].clockText) – \(part.times[part.times.count - 1].clockText))") {
                ForEach(part.times, id: \.self) { time in
                    Button(time.clockText) { setFinish(time) }
                }
            }
        }
    }

    private func menu<Items: View>(_ label: String, @ViewBuilder items: () -> Items) -> some View {
        Menu(content: items) {
            Image(systemName: "chevron.down").font(PaperType.small)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .foregroundStyle(Color.inkSoft)
        .accessibilityLabel(label)
    }

    /// "20 min", "1 h", "1 h 30"
    static func lengthText(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        return minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60)"
    }

    // Only the user's typing goes through these; filling the field in does not count as choosing a time.
    private var typedLength: Binding<String> {
        Binding { lengthText } set: { text in
            guard text != lengthText else { return }
            lengthText = text
            if let minutes = QuickAdd.minutes(from: text) { workspace.quickAdd.setMinutes(minutes) }
        }
    }

    private var typedFinish: Binding<String> {
        Binding { finishText } set: { text in
            guard text != finishText else { return }
            finishText = text
            workspace.quickAdd.typeFinish(text)
        }
    }

    private func setLength(_ minutes: Int) {
        workspace.quickAdd.setMinutes(minutes)
        fillFields()
    }

    private func setFinish(_ date: Date) {
        workspace.quickAdd.setFinish(date)
        fillFields()
    }

    /// The field being edited holds its value as text; the other one is empty and shows it from behind.
    private func fillFields() {
        let now = Date()
        let preview = workspace.quickAdd.preview(now: now)
        lengthText = field == .length ? Self.lengthText(preview.estimateMinutes ?? 0) : ""
        finishText = field == .finish ? (preview.due ?? now).clockText : ""
    }

    private func selectAll() {
        // Default mode only: a click is still being tracked in another mode, and letting go would drop the selection.
        RunLoop.main.perform(inModes: [.default]) {
            MainActor.assumeIsolated {
                for case let panel as NotchPanel in NSApp.windows { (panel.firstResponder as? NSTextView)?.selectAll(nil) }
            }
        }
    }

    private func submit() {
        let now = Date()
        let task = workspace.quickAdd.preview(now: now)
        var added = false
        withAnimation(Motion.navigate) { added = workspace.quickAdd.submit(to: planner) }
        if added {
            lengthText = ""
            finishText = ""
            // It goes to another day's list, so say where.
            if let due = task.due, due > now, !Calendar.current.isDate(due, inSameDayAs: now) {
                workspace.toaster.show("\(due.finishText(now: now)):", task.title, symbol: "calendar")
            }
        }
        focusTitle()
    }

    private func focusTitle() {
        // The field may only just have appeared.
        DispatchQueue.main.async { field = .title }
    }

    private func updateTyping() {
        notch.isTyping = field != nil && !workspace.quickAdd.title.isEmpty
    }
}

private struct FieldBox: ViewModifier {
    let active: Bool
    /// nil: as tall as its text.
    var height: CGFloat? = 28

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 9)
            .frame(height: height)
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.ink.opacity(active ? 1 : 0.22), lineWidth: 1))
            .contentShape(Rectangle())
    }
}
