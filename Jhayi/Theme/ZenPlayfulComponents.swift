import SwiftUI

// The playful half of Jhayi's design language: solid shapes with a visible lip that sink when pressed, thick rounded
// progress, and Zenny talking in speech bubbles. Everything holds still when Reduce Motion is on.

// MARK: - Raised Surfaces

/// A flat face standing on a darker lip, so it reads as something you could press.
private struct ZenRaisedSurface: ViewModifier {
    let fill: Color
    let lip: Color
    var stroke: Color?
    var radius: CGFloat
    var depth: CGFloat
    var isPressed = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                shape
                    .fill(fill)
                    .overlay {
                        if let stroke { shape.strokeBorder(stroke, lineWidth: 2) }
                    }
            }
            .background {
                shape
                    .fill(lip)
                    .offset(y: isPressed ? 0 : depth)
            }
            .offset(y: isPressed ? depth : 0)
            .padding(.bottom, depth)
    }
}

extension View {
    func zenRaised(
        fill: Color,
        lip: Color,
        stroke: Color? = nil,
        radius: CGFloat = 16,
        depth: CGFloat = 4,
        isPressed: Bool = false
    ) -> some View {
        modifier(ZenRaisedSurface(
            fill: fill, lip: lip, stroke: stroke, radius: radius, depth: depth, isPressed: isPressed
        ))
    }

    /// Pops into place when it first appears. Stagger a list by passing each row's index.
    func zenPopIn(_ index: Int = 0) -> some View {
        modifier(ZenPopIn(delay: Double(min(index, 8)) * 0.05))
    }
}

private struct ZenPopIn: ViewModifier {
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(hasAppeared || reduceMotion ? 1 : 0.88)
            .offset(y: hasAppeared || reduceMotion ? 0 : 18)
            .onAppear {
                guard !hasAppeared else { return }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.62).delay(delay)) {
                    hasAppeared = true
                }
            }
    }
}

// MARK: - Button Styles

/// A solid coloured button that sinks onto its lip.
struct ZenChunkyButtonStyle: ButtonStyle {
    var fill: Color = ZenTheme.primaryAction
    var lip: Color = ZenTheme.primaryBevel
    var stroke: Color?
    var radius: CGFloat = 16
    var depth: CGFloat = 5
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .zenRaised(
                fill: fill, lip: lip, stroke: stroke, radius: radius, depth: depth, isPressed: configuration.isPressed
            )
            .contentShape(Rectangle())
            .animation(reduceMotion ? nil : .spring(response: 0.16, dampingFraction: 0.7), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, isPressed in isPressed }
    }
}

extension ButtonStyle where Self == ZenChunkyButtonStyle {
    /// A quiet white button for second choices.
    static var zenSecondary: ZenChunkyButtonStyle {
        ZenChunkyButtonStyle(
            fill: ZenTheme.cardBg, lip: ZenTheme.cardBorder, stroke: ZenTheme.cardBorder, radius: 14, depth: 4
        )
    }

    /// A tile in a list of choices. The chosen one takes on the accent colour.
    static func zenTile(isSelected: Bool, accent: Color = ZenTheme.primaryAction) -> ZenChunkyButtonStyle {
        ZenChunkyButtonStyle(
            fill: isSelected ? ZenTheme.cardTinted : ZenTheme.cardBg,
            lip: isSelected ? accent : ZenTheme.cardBorder,
            stroke: isSelected ? accent : ZenTheme.cardBorder,
            radius: 16,
            depth: 4
        )
    }
}

// MARK: - Progress

/// A thick rounded bar that fills with a little bounce.
struct ZenProgressBar: View {
    let value: Double
    var tint: Color = ZenTheme.primaryAction
    var height: CGFloat = 16
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0

    var body: some View {
        GeometryReader { proxy in
            let fraction = CGFloat(min(1, max(0, shown)))
            let width = fraction > 0 ? max(height, proxy.size.width * fraction) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(ZenTheme.cardBorder)
                Capsule()
                    .fill(tint)
                    .frame(width: width)
                    .overlay(alignment: .top) {
                        Capsule()
                            .fill(.white.opacity(0.32))
                            .frame(height: height * 0.24)
                            .padding(.horizontal, height * 0.5)
                            .padding(.top, height * 0.22)
                            .opacity(width > height * 1.5 ? 1 : 0)
                    }
            }
        }
        .frame(height: height)
        .onAppear { show(value) }
        .onChange(of: value) { _, newValue in show(newValue) }
        .accessibilityHidden(true)
    }

    private func show(_ newValue: Double) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.7)) {
            shown = newValue
        }
    }
}

// MARK: - Zenny Speaks

/// A rounded bubble whose tail points at whoever is speaking.
struct ZenSpeechBubbleShape: InsettableShape {
    enum Tail: Sendable { case leading, bottom }

    var tail: Tail = .leading
    var radius: CGFloat = 18
    var tailSize: CGFloat = 12
    var inset: CGFloat = 0

    func inset(by amount: CGFloat) -> ZenSpeechBubbleShape {
        var shape = self
        shape.inset += amount
        return shape
    }

    func path(in rect: CGRect) -> Path {
        var box = rect.insetBy(dx: inset, dy: inset)
        var pointer = Path()
        switch tail {
        case .leading:
            box.origin.x += tailSize
            box.size.width -= tailSize
            pointer.move(to: CGPoint(x: box.minX + 2, y: box.midY - tailSize))
            pointer.addLine(to: CGPoint(x: box.minX - tailSize, y: box.midY))
            pointer.addLine(to: CGPoint(x: box.minX + 2, y: box.midY + tailSize))
        case .bottom:
            box.size.height -= tailSize
            pointer.move(to: CGPoint(x: box.midX - tailSize, y: box.maxY - 2))
            pointer.addLine(to: CGPoint(x: box.midX, y: box.maxY + tailSize))
            pointer.addLine(to: CGPoint(x: box.midX + tailSize, y: box.maxY - 2))
        }
        pointer.closeSubpath()
        return Path(roundedRect: box, cornerRadius: radius, style: .continuous).union(pointer)
    }
}

/// Zenny beside a speech bubble. Stacks when text is very large.
struct ZennySays<Content: View>: View {
    var mood: ZennyMood = .idle
    var size: CGFloat = 104
    var greets = false
    var glanceTrigger = 0
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize >= .xxLarge {
            VStack(alignment: .leading, spacing: 8) {
                zenny
                bubble(tail: nil)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .center, spacing: 0) {
                zenny
                bubble(tail: .leading)
            }
        }
    }

    private var zenny: some View {
        ZennyMascotView(
            mood: mood, size: size, isInteractive: true, greetsOnAppear: greets, glanceTrigger: glanceTrigger
        )
    }

    @ViewBuilder
    private func bubble(tail: ZenSpeechBubbleShape.Tail?) -> some View {
        let words = content.frame(maxWidth: .infinity, alignment: .leading)
        if let tail {
            let shape = ZenSpeechBubbleShape(tail: tail)
            words
                .padding(14)
                .padding(.leading, 12)
                .background(shape.fill(ZenTheme.cardBg))
                .overlay(shape.strokeBorder(ZenTheme.cardBorder, lineWidth: 2))
        } else {
            words
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(ZenTheme.cardBg))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(ZenTheme.cardBorder, lineWidth: 2)
                )
        }
    }
}

// MARK: - Small Pieces

/// A coloured rounded square holding a white symbol.
struct ZenIconBadge: View {
    let systemImage: String
    var color: Color = ZenTheme.primaryAction
    var side: CGFloat = 38

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: side * 0.46, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: side, height: side)
            .background(RoundedRectangle(cornerRadius: side * 0.3, style: .continuous).fill(color))
            .accessibilityHidden(true)
    }
}

/// A headline number in a raised tile.
struct ZenStatTile: View {
    let value: String
    let label: String
    let systemImage: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZenIconBadge(systemImage: systemImage, color: color, side: 32)
            Text(value)
                .font(ZenTheme.font(.title3, weight: .bold))
                .foregroundStyle(ZenTheme.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(label)
                .font(ZenTheme.font(.caption, weight: .semibold))
                .foregroundStyle(ZenTheme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .zenRaised(fill: ZenTheme.cardBg, lip: ZenTheme.cardBorder, stroke: ZenTheme.cardBorder)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }
}

/// This week's practice as a row of leaves. Rest days are plain, never marked as missed.
struct ZenWeekStrip: View {
    let days: [WeekDayActivity]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                VStack(spacing: 6) {
                    Text(day.shortSymbol)
                        .font(ZenTheme.font(.caption, weight: day.isToday ? .bold : .semibold))
                        .foregroundStyle(day.isToday ? ZenTheme.lineageGreen : ZenTheme.inkSecondary)
                    ZStack {
                        Circle()
                            .fill(day.hasPracticed ? ZenTheme.primaryAction : ZenTheme.subtleSurface)
                        Circle()
                            .strokeBorder(day.isToday ? ZenTheme.primaryAction : .clear, lineWidth: 2.5)
                        if day.hasPracticed {
                            Image(systemName: "leaf.fill")
                                .font(.system(size: 15, weight: .heavy))
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(width: 36, height: 36)
                    .zenPopIn(index)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day.shortSymbol): \(day.hasPracticed ? "practiced" : "rest day")")
            }
        }
    }
}

/// A plain-cased heading above a group of cards.
struct ZenSectionTitle: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(ZenTheme.font(.title3, weight: .bold))
            .foregroundStyle(ZenTheme.inkPrimary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Two or more choices side by side, with the chosen one raised.
struct ZenSegmentedPicker<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(value: Value, title: String)]

    var body: some View {
        HStack(spacing: 10) {
            ForEach(options, id: \.value) { option in
                let isSelected = selection == option.value
                Button {
                    selection = option.value
                } label: {
                    Text(option.title)
                        .font(ZenTheme.font(.subheadline, weight: .bold))
                        .foregroundStyle(isSelected ? ZenTheme.actionInk : ZenTheme.inkSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.zenTile(isSelected: isSelected))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

/// The number beside one step of a protocol.
struct ZenStepNumber: View {
    let number: Int

    init(_ number: Int) { self.number = number }

    var body: some View {
        Text("\(number)")
            .font(ZenTheme.font(.footnote, weight: .heavy))
            .foregroundStyle(.white)
            .padding(6)
            .frame(minWidth: 28, minHeight: 28)
            .background(Circle().fill(ZenTheme.primaryAction))
    }
}

/// Puts a label's symbol in a coloured badge.
struct ZenBadgeLabelStyle: LabelStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            configuration.icon
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(color))
                .accessibilityHidden(true)
            configuration.title
        }
    }
}

extension LabelStyle where Self == ZenBadgeLabelStyle {
    static func zenBadge(_ color: Color) -> ZenBadgeLabelStyle { ZenBadgeLabelStyle(color: color) }
}
