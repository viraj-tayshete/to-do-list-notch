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
        HStack(spacing: 10) {
            TickBox(done: task.done) { workspace.tick(task.id, in: planner) }
            Text(task.title)
                .font(PaperType.body)
                .foregroundStyle(task.done && !justDone ? Color.inkSoft : Color.ink)
                .lineLimit(1)
                .struck(task.done, color: justDone ? .late : .inkSoft, width: justDone ? 1.8 : 1)
                .contentShape(Rectangle())
                .onTapGesture { if !task.done { workspace.quickAdd = QuickAdd(editing: task) } }
                .help(task.title)
            Spacer(minLength: 8)
            if hovering, !task.done {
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
            StruckTitle(title: task.title, done: task.done, font: PaperType.titleFont, width: Self.width - 32, limit: 4, strike: 2.2)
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
}

// MARK: - Add row

/// [ What needs doing?                            ]
/// [ 20 min ] [ by Today 5:40 pm ]          ( Add )
///
/// The text has the full width and grows to three lines before it scrolls.
private struct AddRow: View {
    private enum Field { case title, length, finish }

    @Environment(PlannerStore.self) private var planner
    @Environment(NotchInteraction.self) private var notch
    @Environment(WorkspaceState.self) private var workspace
    @FocusState private var field: Field?
    /// What is being typed into the small fields; empty shows the filled-in value.
    @LocalState private var lengthText = ""
    @LocalState private var finishText = ""

    var body: some View {
        @Bindable var workspace = workspace
        TimelineView(.periodic(from: .now, by: 5)) { context in
            let now = context.date
            let preview = workspace.quickAdd.preview(now: now)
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
                        small($lengthText, .length, value: Self.lengthText(preview.estimateMinutes ?? 0), label: "How long")
                        menu("How long") {
                            ForEach(QuickAdd.presets, id: \.self) { minutes in
                                Button(Self.lengthText(minutes)) { setLength(minutes) }
                            }
                        }
                    }
                    .modifier(FieldBox(active: field == .length))
                    .frame(width: 78)
                    HStack(spacing: 3) {
                        Text("by").foregroundStyle(Color.inkSoft)
                        small($finishText, .finish, value: (preview.due ?? now).finishText(now: now), label: "Finish by")
                        menu("Finish on") {
                            ForEach(0..<7, id: \.self) { offset in
                                let day = Calendar.current.date(byAdding: .day, value: offset, to: now) ?? now
                                Button(day.dayText(now: now)) { workspace.quickAdd.finish = TaskActions.finish(of: preview, on: day, now: now) }
                            }
                        }
                    }
                    .font(PaperType.small)
                    .modifier(FieldBox(active: field == .finish))
                    .frame(width: 158)
                    Spacer(minLength: 0)
                    InkButton(workspace.quickAdd.editing == nil ? "Add" : "Save", action: submit)
                }
            }
            .textFieldStyle(.plain)
            .foregroundStyle(Color.ink)
        }
        .onSubmit(submit)
        .onChange(of: lengthText) { if let minutes = QuickAdd.minutes(from: lengthText) { workspace.quickAdd.setMinutes(minutes) } }
        .onChange(of: finishText) { if let finish = workspace.quickAdd.finish(from: finishText) { workspace.quickAdd.finish = finish } }
        .onChange(of: field) {
            lengthText = ""
            finishText = ""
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
        // The filled-in value is a real value, so it reads as ink rather than as a grey placeholder.
        TextField("", text: text)
            .focused($field, equals: id)
            .background(alignment: .leading) { if text.wrappedValue.isEmpty { Text(value).lineLimit(1).fixedSize() } }
            .font(PaperType.small)
            .monospacedDigit()
            .accessibilityLabel(label)
            .accessibilityValue(value)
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

    private func setLength(_ minutes: Int) {
        lengthText = ""
        workspace.quickAdd.setMinutes(minutes)
    }

    private func submit() {
        var added = false
        withAnimation(Motion.navigate) { added = workspace.quickAdd.submit(to: planner) }
        if added {
            lengthText = ""
            finishText = ""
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
