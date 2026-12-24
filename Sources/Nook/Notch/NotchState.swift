enum NotchState: Equatable {
    case closed, peek, open
}

enum PanelArea: String, CaseIterable, Identifiable {
    case workspace, week, focus, day, insights

    var id: Self { self }

    /// Focus and Day are hidden.
    static let tabs: [PanelArea] = [.workspace, .week, .insights]

    var title: String {
        switch self {
        case .workspace: "Today"
        case .week: "Week"
        case .focus: "Focus"
        case .day: "Day"
        case .insights: "Insights"
        }
    }

    var symbol: String {
        switch self {
        case .workspace: "square.grid.2x2"
        case .week: "rectangle.split.3x1"
        case .focus: "scope"
        case .day: "calendar.day.timeline.left"
        case .insights: "chart.bar.xaxis"
        }
    }
}
