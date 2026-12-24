import SwiftUI

/// Tasks finished against planned over the last 7 days. A task counts on the day it was due.
nonisolated struct WeekProgress: Equatable {
    struct Day: Identifiable, Equatable {
        var date: Date
        var planned = 0
        var finished = 0
        var id: Date { date }
    }

    /// Oldest first, ending today.
    var days: [Day] = []
    var onTime = 0
    var planned: Int { days.reduce(0) { $0 + $1.planned } }
    var finished: Int { days.reduce(0) { $0 + $1.finished } }

    init(tasks: [TaskItem], now: Date = Date(), calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        days = (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }.map { Day(date: $0) }
        for task in tasks where task.done || task.archivedAt == nil {
            guard let due = task.due, let index = days.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: due) }) else { continue }
            days[index].planned += 1
            guard task.done else { continue }
            days[index].finished += 1
            let limit = task.hasTime ? due : calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: due)) ?? due
            if let completed = task.completedAt, completed <= limit { onTime += 1 }
        }
    }
}

struct WeekProgressView: View {
    @Environment(PlannerStore.self) private var planner
    @LocalState private var grown = false

    var body: some View {
        let progress = WeekProgress(tasks: planner.tasks)
        HStack(spacing: 10) {
            PaperCard(fill: .notePink) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Last 7 days").font(PaperType.title)
                    Spacer(minLength: 0)
                    Text("\(progress.finished)").font(.system(size: 52, weight: .medium)).monospacedDigit()
                    Text("of \(progress.planned) tasks finished").font(PaperType.small).monospacedDigit()
                    DashedLine().padding(.vertical, 6)
                    Text(onTimeLine(progress)).font(PaperType.small).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(width: 200)
            PaperCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        Text("Finished vs planned").font(PaperType.title)
                        Spacer(minLength: 0)
                        key(1, "Finished")
                        key(Self.plannedShade, "Planned")
                    }
                    bars(progress.days)
                }
            }
        }
        .onAppear { grown = true }
    }

    private static let plannedShade = 0.16

    private func onTimeLine(_ progress: WeekProgress) -> String {
        progress.finished == 0 ? "Nothing finished yet." : "\(progress.onTime) of \(progress.finished) on time."
    }

    private func key(_ shade: Double, _ text: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(Color.ink.opacity(shade)).frame(width: 9, height: 9)
            Text(text).font(PaperType.small).foregroundStyle(Color.inkSoft)
        }
    }

    private func bars(_ days: [WeekProgress.Day]) -> some View {
        let top = CGFloat(max(days.map(\.planned).max() ?? 0, 1))
        return HStack(alignment: .bottom, spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                let isToday = index == days.count - 1
                VStack(spacing: 6) {
                    GeometryReader { proxy in
                        ZStack(alignment: .bottom) {
                            bar(Color.ink.opacity(Self.plannedShade), proxy.size.height * CGFloat(day.planned) / top)
                            // Finished grows from the baseline, one day after the other.
                            bar(.ink, grown ? proxy.size.height * CGFloat(day.finished) / top : 0)
                                .animation(Motion.bar.delay(Motion.isReduced ? 0 : Double(index) * 0.12), value: grown)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    }
                    Text(day.planned == 0 ? "–" : "\(day.finished)/\(day.planned)")
                        .font(PaperType.small).monospacedDigit().foregroundStyle(Color.inkSoft)
                    Text(isToday ? "Today" : day.date.formatted(.dateTime.weekday(.abbreviated)))
                        .font(PaperType.small).foregroundStyle(isToday ? Color.ink : Color.inkSoft)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.date.formatted(.dateTime.weekday(.wide))): \(day.finished) of \(day.planned) finished")
            }
        }
    }

    private func bar(_ color: Color, _ height: CGFloat) -> some View {
        UnevenRoundedRectangle(topLeadingRadius: 5, topTrailingRadius: 5, style: .continuous)
            .fill(color)
            .frame(width: 30, height: height)
    }
}
