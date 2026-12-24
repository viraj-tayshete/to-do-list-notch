// Adapted from Pullo (MIT, (c) 2026 Gabriel Jordan)
import SwiftUI

struct NotchRootView: View {
    @Environment(NotchInteraction.self) private var notch
    @Environment(FocusTimer.self) private var focus

    var body: some View {
        let state = notch.state
        let size = notch.layout.size(for: state)
        let radii = notch.layout.radii(for: state)
        let shape = NotchShape(topRadius: radii.top, bottomRadius: radii.bottom)

        panel(state: state, size: size, radii: radii, shape: shape)
        // No notch to extend: closed and idle, Nook is only an invisible hover zone at the top center.
        .opacity(state == .closed && !notch.geometry.hasNotch && notch.liveActivity == nil ? 0 : 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(Motion.peek, value: notch.liveActivity)
    }

    private func panel(state: NotchState, size: CGSize, radii: (top: CGFloat, bottom: CGFloat), shape: NotchShape) -> some View {
        VStack(spacing: 0) {
            if state == .closed, let live = notch.liveActivity {
                LiveActivityWings(activity: live, notchWidth: notch.geometry.notchSize.width, height: notch.geometry.notchSize.height)
                    .transition(.opacity)
            } else if state == .open {
                NotchHeaderBar()
                    .transition(.reveal(delay: 0.07))
            } else {
                Color.clear.frame(height: notch.geometry.notchSize.height)
            }
            if state == .peek, let alert = notch.peekAlert {
                if notch.isDrop {
                    DropView(alert: alert)
                        .frame(width: size.width)
                        .id(alert.id)
                        .transition(.uncovered)
                } else {
                    PeekView(alert: alert) { notch.tapPeek(alert) }
                        .id(alert.id)
                        .transition(.reveal(delay: 0.08))
                }
            }
            if state == .open {
                ExpandedView()
                    .transition(.reveal(delay: 0.07))
            }
        }
        .frame(width: size.width)
        // The drop widens before it grows down; everything else moves both together.
        .animation(notch.isDrop ? Motion.dropWidth : state == .open ? Motion.open : Motion.dropClose, value: notch.isDrop)
        .frame(height: size.height, alignment: .top)
        .padding(.horizontal, radii.top)
        .background { NotchBackground(state: state, shape: shape, notchWidth: notch.geometry.notchSize.width, height: size.height) }
        .clipShape(shape)
        .compositingGroup()
        .shadow(color: shadowColor(for: state), radius: state == .open ? 26 : 14, y: state == .closed ? 2 : 8)
    }
}

extension NotchRootView {
    /// Black drop shadow when open; a soft green glow around the closed notch during a break.
    fileprivate func shadowColor(for state: NotchState) -> Color {
        if state == .closed, focus.phase?.isBreak == true, notch.liveActivity == .focus { return BreakGreen.glow }
        return .black.opacity(state == .closed ? 0 : 0.55)
    }
}

struct AreaSwitcher: View {
    @Environment(NotchInteraction.self) private var notch

    var body: some View {
        HStack(spacing: 2) {
            ForEach(PanelArea.tabs) { area in
                OvalTab(area.title, selected: notch.area == area, ink: .white) { notch.show(area) }
            }
        }
    }
}

struct ExpandedView: View {
    @Environment(NotchInteraction.self) private var notch
    @Environment(WorkspaceState.self) private var workspace
    @Environment(PlannerStore.self) private var planner
    @Environment(FocusTimer.self) private var focus
    @Environment(AppSettings.self) private var settings

    var body: some View {
        ZStack {
            switch notch.area {
            case .week: WeekView().transition(.blurFade)
            case .insights: WeekProgressView().transition(.blurFade)
            // Focus and Day are hidden.
            case .workspace, .focus, .day: TodayView().transition(.blurFade)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 2)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay { FocusPickerOverlay() }
        .onAppear {
            notch.onEscape = { [workspace] in workspace.dismissOverlayIfOpen() }
            notch.keyInterceptor = { [workspace, planner, focus, settings, notch] event in
                // The Focus tab's built-in picker (no focus yet, or one without a task).
                let inlinePicker = notch.area == .focus && (!focus.isActive || focus.taskID == nil)
                return PanelOverlayKeys.handle(event, workspace: workspace, planner: planner, focus: focus, settings: settings, inlinePicker: inlinePicker)
            }
        }
        .onDisappear {
            notch.onEscape = nil
            notch.keyInterceptor = nil
            workspace.closeFocusPicker()
        }
    }
}
