import SwiftUI

extension Color {
    static let paper = Color(red: 0xFB / 255, green: 0xFA / 255, blue: 0xF7 / 255)
    static let ink = Color(red: 0x1B / 255, green: 0x1B / 255, blue: 0x1B / 255)
    static let inkSoft = Color(red: 0x6D / 255, green: 0x6A / 255, blue: 0x64 / 255)
    /// Only lateness, the finishing strike and the priority dot.
    static let late = Color(red: 0xD9 / 255, green: 0x26 / 255, blue: 0x1C / 255)
    static let noteYellow = Color(red: 0xFB / 255, green: 0xF2 / 255, blue: 0xA7 / 255)
    static let notePink = Color(red: 0xF8 / 255, green: 0xD4 / 255, blue: 0xDC / 255)
    static let noteBlue = Color(red: 0xD3 / 255, green: 0xE5 / 255, blue: 0xF4 / 255)
}

/// Text on paper. Three sizes per view: a serif card title, `body` and `small`.
enum PaperType {
    static let title = Font.system(size: 20, weight: .medium, design: .serif)
    static let titleFont = serif(20)
    static let body = Font.system(size: 13)
    /// A priority task's name.
    static let bodyBold = Font.system(size: 13, weight: .bold)
    static let small = Font.system(size: 11, weight: .medium)

    /// New York, for measuring.
    static func serif(_ size: CGFloat) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: .medium)
        return base.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: size) } ?? base
    }

    static func width(_ text: String, _ font: NSFont) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).width.rounded(.up)
    }

    /// Breaks a title into at most `limit` lines, so each line can be struck on its own.
    static func lines(_ text: String, font: NSFont, width: CGFloat, limit: Int) -> [String] {
        var lines: [String] = []
        for word in text.split(separator: " ").map(String.init) {
            if let last = lines.last, lines.count == limit || Self.width("\(last) \(word)", font) <= width {
                lines[lines.count - 1] = "\(last) \(word)"
            } else {
                lines.append(word)
            }
        }
        return lines
    }
}

/// A faint grain, drawn once and tiled.
private enum Grain {
    static let tile: Image? = {
        let side = 128
        var generator = SystemRandomNumberGenerator()
        let pixels = (0..<side * side).map { _ in UInt8.random(in: 0...255, using: &generator) }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: side,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: provider,
                                  decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return nil }
        return Image(decorative: image, scale: 2)
    }()
}

/// A sheet of paper (or a note, in a note colour) with ink on it.
struct PaperCard<Content: View>: View {
    var fill: Color = .paper
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(Color.ink)
            .background {
                ZStack {
                    fill
                    Grain.tile?.resizable(resizingMode: .tile).opacity(0.03)
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            // The panel is dark; cursors and menus on paper are not.
            .environment(\.colorScheme, .light)
            .tint(Color.ink)
    }
}

/// Hairline dashed divider between tasks.
struct DashedLine: View {
    var body: some View {
        Rule()
            .stroke(Color.ink.opacity(0.28), style: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
            .frame(height: 1)
    }

    private nonisolated struct Rule: Shape {
        func path(in rect: CGRect) -> Path {
            Path { $0.move(to: CGPoint(x: rect.minX, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
        }
    }
}

/// A hairline oval, filled as one path: a stroked `Capsule` leaves stray ticks at its ends.
nonisolated struct OvalOutline: Shape {
    func path(in rect: CGRect) -> Path {
        let line = rect.insetBy(dx: 0.5, dy: 0.5)
        return Path(roundedRect: line, cornerRadius: line.height / 2, style: .circular)
            .strokedPath(StrokeStyle(lineWidth: 1))
    }
}

/// An oval outline pill: outlined only when selected.
struct OvalTab: View {
    let title: String
    let selected: Bool
    let ink: Color
    let action: () -> Void

    init(_ title: String, selected: Bool, ink: Color = .ink, action: @escaping () -> Void) {
        self.title = title
        self.selected = selected
        self.ink = ink
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(PaperType.small)
                .monospacedDigit()
                .foregroundStyle(ink.opacity(selected ? 1 : 0.62))
                .padding(.horizontal, 11)
                .frame(height: 22)
                .overlay { if selected { OvalOutline().fill(ink) } }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The hand-drawn line through a finished task: left to right, slightly uneven.
nonisolated struct StrikeLine: Shape {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let y = rect.midY + rect.height * 0.05
        var path = Path()
        path.move(to: CGPoint(x: rect.minX - 3, y: y + 1.2))
        path.addCurve(
            to: CGPoint(x: rect.minX + rect.width * 0.55, y: y - 0.6),
            control1: CGPoint(x: rect.minX + rect.width * 0.18, y: y - 2.2),
            control2: CGPoint(x: rect.minX + rect.width * 0.38, y: y + 1.8)
        )
        path.addCurve(
            to: CGPoint(x: rect.maxX + 4, y: y - 1.6),
            control1: CGPoint(x: rect.minX + rect.width * 0.72, y: y - 2.4),
            control2: CGPoint(x: rect.minX + rect.width * 0.88, y: y + 1.4)
        )
        return path.trimmedPath(from: 0, to: progress)
    }
}

extension View {
    /// Draws the strike through a one-line name when `done` turns true.
    func struck(_ done: Bool, color: Color = .late, width: CGFloat = 1.8) -> some View {
        overlay {
            StrikeLine(progress: done ? 1 : 0)
                .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .opacity(done ? 1 : 0)
                .animation(done ? Motion.strike : Motion.fade, value: done)
                .allowsHitTesting(false)
        }
    }
}

/// A name that may wrap, with the strike drawn through every line.
struct StruckTitle: View {
    let title: String
    let done: Bool
    let font: NSFont
    let width: CGFloat
    var limit = 2
    var strike: CGFloat = 1.8

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(PaperType.lines(title, font: font, width: width, limit: limit).enumerated()), id: \.offset) { _, line in
                Text(line).font(Font(font)).lineLimit(1).struck(done, width: strike)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .help(title)
    }
}

/// The round tick box in front of a task.
struct TickBox: View {
    let done: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(Color.ink, lineWidth: 1.2)
                Circle().fill(Color.ink).scaleEffect(done ? 1 : 0.01)
                Image(systemName: "checkmark")
                    .font(.system(size: 8, weight: .heavy))
                    .foregroundStyle(Color.paper)
                    .opacity(done ? 1 : 0)
            }
            .frame(width: 16, height: 16)
            .contentShape(Rectangle().inset(by: -5))
            .animation(Motion.pop, value: done)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(done ? "Mark not done" : "Done")
    }
}

/// The red dot beside a priority task.
struct PriorityDot: View {
    static let size: CGFloat = 7

    var body: some View {
        Circle().fill(Color.late).frame(width: Self.size, height: Self.size)
            .accessibilityLabel("Priority")
    }
}

/// The flag that shows while the pointer is on a task.
struct PriorityFlag: View {
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: on ? "flag.fill" : "flag")
                .font(PaperType.small)
                .foregroundStyle(on ? Color.late : Color.inkSoft)
                .contentShape(Rectangle().inset(by: -4))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Self.label(on: on))
        .help(Self.label(on: on))
    }

    static func label(on: Bool) -> String { on ? "Remove priority" : "Make priority" }
}

/// Filled ink button on paper.
struct InkButton: View {
    let title: String
    let action: () -> Void

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(PaperType.small)
                .foregroundStyle(Color.paper)
                .padding(.horizontal, 14)
                .frame(height: 26)
                .background(Capsule().fill(Color.ink))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
