import SwiftUI

struct PeekView: View {
    let alert: NotchAlert
    let onTap: () -> Void

    @Environment(FocusTimer.self) private var focus
    @Environment(AppSettings.self) private var settings
    @Environment(PlannerStore.self) private var planner
    @Environment(NotchInteraction.self) private var notch

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: alert.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(alert.tint)
                .frame(width: 30, height: 30)
                .background(Circle().fill(alert.tint.opacity(0.18)))
            VStack(alignment: .leading, spacing: 1) {
                Text(alert.headline)
                    .font(Typography.title)
                    .foregroundStyle(Color.textPrimary)
                    .lineLimit(1)
                if let detail = alert.detail, !detail.isEmpty {
                    Text(detailText(detail))
                        .font(.system(size: 11))
                        .foregroundStyle(Color.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if let task = finishedTask {
                Button {
                    withAnimation(Motion.navigate) { planner.toggle(task.id) }
                } label: {
                    Text("Mark done")
                        .font(Typography.caption)
                        .foregroundStyle(alert.tint)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(Capsule().fill(alert.tint.opacity(0.18)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
            if alert.kind == .taskCheckIn {
                CheckInActions(style: .compact)
            } else if alert.kind == .blockSoon || alert.kind == .blockStart {
                BlockActions(alert: alert)
            } else if alert.kind == .breakFinished, alert.taskID != nil {
                Button {
                    notch.dismissPeekNow()
                } label: {
                    Text("Later")
                        .font(Typography.caption)
                        .foregroundStyle(Color.textSecondary)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(Capsule().fill(Color.surfaceRaised))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            if let action {
                Button(action: action.run) {
                    Text(action.title)
                        .font(Typography.caption)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 26)
                        .background(Capsule().fill(alert.tint))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .frame(height: 56)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }

    /// Adds the break emoji row to "Focus done" while a break is running, and 💪 to "Break over".
    private func detailText(_ detail: String) -> String {
        switch alert.kind {
        case .taskCheckIn:
            let spent = alert.taskID.map { planner.focusTime(for: $0) } ?? 0
            return "Time's up · \(TaskTime.text(spent)) so far"
        case .focusFinished where focus.phase?.isBreak == true:
            return "\(detail) \(BreakTips.emojiRow)"
        case .breakFinished:
            return "\(detail) 💪"
        default:
            return detail
        }
    }

    private struct PillAction {
        var title: String
        var run: () -> Void
    }

    /// The open task the just-finished focus was logged against.
    private var finishedTask: TaskItem? {
        guard alert.kind == .focusFinished, let task = planner.task(focus.taskID), !task.done else { return nil }
        return task
    }

    private var preset: FocusPreset { .with(id: settings.focusPresetID) }

    private var action: PillAction? {
        switch alert.kind {
        case .focusFinished:
            if focus.isActive {
                return PillAction(title: "Done") { focus.stop() }
            }
            // Plain countdowns ("Time's up") have no follow-up.
            guard alert.symbol != "timer" else { return nil }
            return PillAction(title: "Start break") { focus.startBreak() }
        case .breakFinished:
            return PillAction(title: alert.taskID == nil ? "Start focus" : "Continue") {
                focus.startNextFocus()
                if alert.taskID != nil { notch.dismissPeekNow() }
            }
        case .focusPaused:
            guard focus.isPaused else { return nil }
            return PillAction(title: "Resume") { focus.resume() }
        default:
            return nil
        }
    }
}

/// A late task's drop: what, when, "+10 min" and Done. The note sways while it waits and settles when done.
struct DropView: View {
    static let height: CGFloat = 92
    private static let noteSize: CGFloat = 54
    private static let margin: CGFloat = 18
    private static let gap: CGFloat = 14
    /// The two buttons side by side.
    private static let buttonsWidth: CGFloat = 143
    /// Everything beside the title.
    static let titleInset = margin * 2 + noteSize + gap

    static func titleWidth(_ title: String) -> CGFloat {
        max(PaperType.width(title, PaperType.serif(17)), buttonsWidth)
    }

    let alert: NotchAlert
    @Environment(NotchInteraction.self) private var notch
    @Environment(PlannerStore.self) private var planner
    @LocalState private var swaying = false

    var body: some View {
        if let task = planner.task(alert.taskID) {
            let more = notch.lateTasks.count { $0.id != task.id }
            HStack(spacing: Self.gap) {
                note(done: task.done)
                VStack(alignment: .leading, spacing: 0) {
                    Button { notch.tapPeek(alert) } label: {
                        Text(task.title)
                            .font(.system(size: 17, weight: .medium, design: .serif))
                            .foregroundStyle(Color.white)
                            .lineLimit(1)
                            .struck(task.done, width: 2.2)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Open the list")
                    when(task, more: more).padding(.top, 2)
                    HStack(spacing: 8) {
                        tenMore(task)
                        done(task)
                    }
                    .padding(.top, 9)
                }
            }
            .padding(.horizontal, Self.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: Self.height, alignment: .top)
            .padding(.top, 4)
            .onAppear { swaying = !Motion.isReduced }
        }
    }

    private func when(_ task: TaskItem, more: Int) -> some View {
        TimelineView(.periodic(from: task.due ?? .now, by: 60)) { context in
            let late = context.date.timeIntervalSince(task.due ?? context.date)
            HStack(spacing: 5) {
                Text((task.due ?? context.date).clockText).foregroundStyle(Color.textSecondary)
                if !task.done, late >= 0 {
                    Text(late < TaskTime.minimum ? "time's up" : TaskTime.late(late)).foregroundStyle(Color.late)
                }
                if more > 0 { Text("+\(more)").foregroundStyle(Color.textSecondary) }
            }
            .font(.system(size: 12, weight: .medium))
            .monospacedDigit()
        }
    }

    private func tenMore(_ task: TaskItem) -> some View {
        Button {
            TaskActions.postpone(task.id, minutes: 10, in: planner)
            notch.dismissPeekNow()
        } label: {
            Text("+10 min")
                .font(.system(size: 12, weight: .medium))
                .fixedSize()
                .foregroundStyle(Color.white)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(Capsule().fill(Color.white.opacity(0.16)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .opacity(task.done ? 0.4 : 1)
        .allowsHitTesting(!task.done)
    }

    private func done(_ task: TaskItem) -> some View {
        Button {
            planner.toggle(task.id)
            notch.finishDrop()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: task.done ? "checkmark.circle.fill" : "circle")
                    .contentTransition(.symbolEffect(.replace))
                Text("Done")
            }
            .font(.system(size: 12, weight: .medium))
            .fixedSize()
            .foregroundStyle(Color.ink)
            .padding(.leading, 8)
            .padding(.trailing, 11)
            .frame(height: 26)
            .background(Capsule().fill(Color.paper))
            .contentShape(Capsule())
            .animation(Motion.fade, value: task.done)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!task.done)
    }

    /// A small tilted sticky note, held by a red pin.
    private func note(done: Bool) -> some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(Color.noteYellow)
            .frame(width: Self.noteSize, height: Self.noteSize)
            .overlay {
                Scribble(ticked: done ? 1 : 0)
                    .stroke(Color.ink, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .animation(Motion.strike, value: done)
            }
            .overlay(alignment: .top) {
                Circle().fill(Color.late).frame(width: 9, height: 9).offset(y: -4)
            }
            .rotationEffect(.degrees(done || Motion.isReduced ? -4 : swaying ? -2 : -6), anchor: .top)
            .animation(done || Motion.isReduced ? Motion.pop : .easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: swaying && !done)
            .accessibilityHidden(true)
    }

    /// Two written lines, and a tick over them once `ticked` reaches 1.
    private nonisolated struct Scribble: Shape {
        var ticked: CGFloat

        var animatableData: CGFloat {
            get { ticked }
            set { ticked = newValue }
        }

        func path(in rect: CGRect) -> Path {
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + rect.width * x, y: rect.minY + rect.height * y) }
            var path = Path()
            if ticked < 1 {
                var lines = Path()
                lines.move(to: point(0.2, 0.4))
                lines.addCurve(to: point(0.78, 0.38), control1: point(0.38, 0.34), control2: point(0.58, 0.45))
                lines.move(to: point(0.2, 0.62))
                lines.addCurve(to: point(0.58, 0.61), control1: point(0.32, 0.57), control2: point(0.46, 0.67))
                path.addPath(lines.trimmedPath(from: 0, to: 1 - ticked))
            }
            if ticked > 0 {
                var tick = Path()
                tick.move(to: point(0.26, 0.54))
                tick.addLine(to: point(0.44, 0.72))
                tick.addLine(to: point(0.76, 0.32))
                path.addPath(tick.trimmedPath(from: 0, to: ticked))
            }
            return path
        }
    }
}
