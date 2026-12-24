import SwiftUI

/// Four days as columns, starting today. Drag a task to another day; it keeps its time of day.
struct WeekView: View {
    private struct Drag {
        var task: TaskItem
        var location: CGPoint
    }

    @Environment(PlannerStore.self) private var planner
    @Environment(WorkspaceState.self) private var workspace
    @LocalState private var page = 0
    @LocalState private var drag: Drag?
    @LocalState private var hovered: TaskItem.ID?

    private static let columns = 4
    private static let spacing: CGFloat = 10
    private static let space = "week"

    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { context in
            let now = context.date
            let days = (0..<Self.columns).compactMap { Calendar.current.date(byAdding: .day, value: page * Self.columns + $0, to: Calendar.current.startOfDay(for: now)) }
            VStack(spacing: 6) {
                header(days, now: now)
                GeometryReader { proxy in
                    let width = (proxy.size.width - Self.spacing * CGFloat(Self.columns - 1)) / CGFloat(Self.columns)
                    let target = drag.flatMap { day(at: $0.location, width: width, days: days, height: proxy.size.height) }
                    HStack(alignment: .top, spacing: Self.spacing) {
                        ForEach(days, id: \.self) { day in
                            column(day, now: now, targeted: target == day, width: width, days: days, height: proxy.size.height)
                                .frame(width: width)
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        if let drag { chip(drag.task, width: width).position(x: drag.location.x + width * 0.42, y: drag.location.y) }
                    }
                }
                .coordinateSpace(name: Self.space)
            }
        }
    }

    private func header(_ days: [Date], now: Date) -> some View {
        HStack(spacing: 4) {
            if let first = days.first, let last = days.last {
                Text("\(first.formatted(.dateTime.day().month(.abbreviated))) – \(last.formatted(.dateTime.day().month(.abbreviated)))")
                    .font(PaperType.small).monospacedDigit()
                    .foregroundStyle(Color.textSecondary)
            }
            Spacer(minLength: 0)
            arrow("chevron.left", label: "Earlier", by: -1).disabled(page == 0).opacity(page == 0 ? 0.3 : 1)
            arrow("chevron.right", label: "Later", by: 1)
        }
        .frame(height: 22)
    }

    private func arrow(_ symbol: String, label: String, by delta: Int) -> some View {
        Button { withAnimation(Motion.tab) { page = max(page + delta, 0) } } label: {
            Image(systemName: symbol)
                .font(PaperType.small)
                .foregroundStyle(Color.textPrimary)
                .frame(width: 26, height: 22, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    /// Today also carries whatever is late.
    private func tasks(on day: Date, now: Date) -> [TaskItem] {
        let calendar = Calendar.current
        let list = calendar.isDate(day, inSameDayAs: now)
            ? planner.todayTasks(now: now, keeping: workspace.finishing)
            : planner.tasks.filter { task in
                (task.isOpen || workspace.finishing.contains(task.id)) && task.due.map { calendar.isDate($0, inSameDayAs: day) } == true
            }
        return list.sorted(by: PlannerStore.ordering)
    }

    private func column(_ day: Date, now: Date, targeted: Bool, width: CGFloat, days: [Date], height: CGFloat) -> some View {
        let isToday = Calendar.current.isDate(day, inSameDayAs: now)
        let tasks = tasks(on: day, now: now)
        return PaperCard(fill: isToday ? .noteBlue : .paper) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(isToday ? "Today" : day.formatted(.dateTime.weekday(.wide)))
                        .font(PaperType.title).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    Text("\(tasks.count { !$0.done })").font(PaperType.small).monospacedDigit().foregroundStyle(Color.inkSoft)
                }
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(tasks) { task in
                            let lifted = drag?.task.id == task.id
                            VStack(spacing: 0) {
                                if task.id != tasks.first?.id { DashedLine() }
                                row(task, now: now, width: width)
                            }
                            // The lifted row stays in place, flat, so the drag keeps its source.
                            .frame(height: lifted ? 0 : nil, alignment: .top)
                            .clipped()
                            .opacity(lifted ? 0 : 1)
                            .gesture(dragGesture(task, width: width, days: days, height: height))
                            .transition(.opacity)
                        }
                    }
                    .animation(Motion.navigate, value: tasks.map(\.id))
                }
            }
        }
        .overlay {
            if targeted { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.ink, lineWidth: 1.5).padding(3) }
        }
    }

    private func row(_ task: TaskItem, now: Date, width: CGFloat) -> some View {
        let late = task.isOpen && task.isOverdue(now: now)
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            TickBox(done: task.done) { workspace.tick(task.id, in: planner) }
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4.5 }
            if task.isPriority {
                PriorityDot().padding(.trailing, -2).alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4.5 }
            }
            VStack(alignment: .leading, spacing: 2) {
                // The card's margins (28), the tick box and its gap (24), the dot and its gap, and room for the strike's end.
                StruckTitle(title: task.title, done: task.done, font: .systemFont(ofSize: 13, weight: task.isPriority ? .bold : .regular),
                            width: width - 28 - 24 - 4 - (task.isPriority ? PriorityDot.size + 6 : 0))
                if let due = task.due, task.hasTime {
                    Text(late ? TaskTime.late(now.timeIntervalSince(due)) : due.clockText)
                        .font(PaperType.small).monospacedDigit()
                        .foregroundStyle(late ? Color.late : Color.inkSoft)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 7)
        .contentShape(Rectangle())
        .overlay(alignment: .bottomTrailing) {
            if hovered == task.id, drag == nil, !task.done {
                PriorityFlag(on: task.isPriority) { TaskActions.togglePriority(task.id, in: planner) }.padding(.bottom, 8)
            }
        }
        .onHover { inside in
            if inside { hovered = task.id } else if hovered == task.id { hovered = nil }
        }
        .contextMenu {
            if !task.done {
                Button(PriorityFlag.label(on: task.isPriority)) { TaskActions.togglePriority(task.id, in: planner) }
            }
        }
    }

    /// The lifted row: a raised chip that follows the pointer.
    private func chip(_ task: TaskItem, width: CGFloat) -> some View {
        HStack(spacing: 8) {
            Circle().strokeBorder(Color.ink, lineWidth: 1.2).frame(width: 16, height: 16)
            if task.isPriority { PriorityDot() }
            Text(task.title).font(task.isPriority ? PaperType.bodyBold : PaperType.body).foregroundStyle(Color.ink).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(width: width, height: 34)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.paper))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.ink.opacity(0.12)))
        .shadow(color: .black.opacity(0.35), radius: 10, y: 5)
        .allowsHitTesting(false)
        .transition(.opacity.animation(Motion.hover))
    }

    // MARK: Drag

    private func day(at point: CGPoint, width: CGFloat, days: [Date], height: CGFloat) -> Date? {
        let index = Int((point.x / (width + Self.spacing)).rounded(.down))
        return point.x >= 0 && (0...height).contains(point.y) && days.indices.contains(index) ? days[index] : nil
    }

    private func dragGesture(_ task: TaskItem, width: CGFloat, days: [Date], height: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named(Self.space))
            .onChanged { value in
                guard !task.done else { return }
                if drag == nil {
                    withAnimation(Motion.navigate) { drag = Drag(task: task, location: value.location) }
                } else {
                    drag?.location = value.location
                }
            }
            .onEnded { value in
                let target = day(at: value.location, width: width, days: days, height: height)
                withAnimation(Motion.navigate) {
                    drag = nil
                    guard let target, !task.done, task.due.map({ Calendar.current.isDate($0, inSameDayAs: target) }) != true else { return }
                    var moved = task
                    moved.due = TaskActions.finish(of: task, on: target)
                    moved.hasTime = true
                    planner.update(moved)
                }
            }
    }
}
