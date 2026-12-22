import SwiftUI

/// One stage of the path: a bold banner, then a winding trail with one stone for each recommended sit and a golden
/// stone at the end. Every stone can be opened at any time. Nothing on the path is ever locked.
struct PathStageSection: View {
    let spec: JhanaStageCurriculum
    let readiness: StageReadinessReport
    let isActive: Bool
    let hidesProgress: Bool
    let onOpenGuide: () -> Void
    let onSit: () -> Void

    private var tone: ZenTone { .stage(spec.stage.rawValue) }

    var body: some View {
        VStack(spacing: 18) {
            banner
            PathTrail(
                spec: spec,
                readiness: readiness,
                tone: tone,
                isActive: isActive,
                hidesProgress: hidesProgress,
                onOpenGuide: onOpenGuide,
                onSit: onSit
            )
        }
    }

    private var banner: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(spec.title)
                    .font(ZenTheme.font(.caption, weight: .heavy))
                Text(spec.paliTitle)
                    .font(ZenTheme.font(.title2, weight: .heavy))
                    .accessibilityAddTraits(.isHeader)
                Text("\(spec.simileTitle) · \(spec.recommendedDurationRange)")
                    .font(ZenTheme.font(.footnote, weight: .semibold))
            }
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)

            if !hidesProgress {
                VStack(alignment: .leading, spacing: 6) {
                    ZenProgressBar(value: readiness.sitProgressFraction, tint: ZenTheme.lotusGold)
                    Text("\(readiness.qualifyingSitsCompleted)/\(readiness.recommendedSits) sits · \(readiness.distinctDaysPracticed)/\(readiness.requiredDistinctDays) days")
                        .font(ZenTheme.font(.caption, weight: .bold))
                        .foregroundStyle(.white)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Stage \(spec.stage.rawValue) readiness")
                .accessibilityValue("\(readiness.qualifyingSitsCompleted) of \(readiness.recommendedSits) qualifying sits across \(readiness.distinctDaysPracticed) of \(readiness.requiredDistinctDays) days")
            }

            Button(action: onOpenGuide) {
                Label("Protocol & Vasī", systemImage: "book.closed.fill")
                    .font(ZenTheme.font(.subheadline, weight: .bold))
                    .foregroundStyle(ZenTheme.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(ZenChunkyButtonStyle(
                fill: ZenTheme.cardBg, lip: ZenTheme.cardBorder, radius: 14, depth: 4
            ))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .zenRaised(fill: tone.fill, lip: tone.lip, radius: 22, depth: 6)
    }
}

// MARK: - Winding Trail

private struct PathTrail: View {
    let spec: JhanaStageCurriculum
    let readiness: StageReadinessReport
    let tone: ZenTone
    let isActive: Bool
    let hidesProgress: Bool
    let onOpenGuide: () -> Void
    let onSit: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private static let slot: CGFloat = 96
    private static let sway: CGFloat = 68
    private static let width: CGFloat = 330

    private var sitCount: Int { readiness.recommendedSits }
    private var sitsDone: Int { hidesProgress ? 0 : min(readiness.qualifyingSitsCompleted, sitCount) }
    private var nextSit: Int { min(sitsDone, sitCount - 1) }
    private var height: CGFloat { CGFloat(sitCount + 1) * Self.slot }

    /// Alternate stages bend opposite ways, so the whole path snakes down the screen.
    private var bend: CGFloat { spec.stage.rawValue.isMultiple(of: 2) ? -1 : 1 }

    private var stones: [CGPoint] {
        (0...sitCount).map { index in
            CGPoint(
                x: Self.width / 2 + bend * Self.sway * CGFloat(sin(Double(index) * .pi / 3)),
                y: Self.slot * (CGFloat(index) + 0.5)
            )
        }
    }

    var body: some View {
        let stones = self.stones
        ZStack(alignment: .topLeading) {
            PathTrailLine(points: stones)
                .stroke(ZenTheme.cardBorder, style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
            if sitsDone > 0 {
                PathTrailLine(points: Array(stones.prefix(sitsDone + 1)))
                    .stroke(tone.fill, style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
            }

            scenery
                .position(x: Self.width / 2 - bend * 92, y: Self.slot * 2)

            ForEach(0..<sitCount, id: \.self) { index in
                let isNext = isActive && index == nextSit
                PathStone(
                    symbol: symbol(for: index, isNext: isNext),
                    fill: index < sitsDone || isNext ? tone.fill : ZenTheme.cardBg,
                    lip: index < sitsDone || isNext ? tone.lip : ZenTheme.cardBorder,
                    ink: index < sitsDone || isNext ? .white : ZenTheme.inkMuted,
                    stroke: index < sitsDone || isNext ? nil : ZenTheme.cardBorder,
                    callsOut: isNext,
                    action: onSit
                )
                .accessibilityLabel(label(for: index, isNext: isNext))
                .accessibilityHint("Opens the sit setup for this stage.")
                .zenPopIn(index)
                .position(stones[index])
            }

            PathStone(
                symbol: "sparkles",
                fill: isMature ? ZenTheme.lotusGold : ZenTheme.cardWarm,
                lip: isMature ? ZenTheme.lotusGoldBevel : ZenTheme.lotusGold,
                ink: isMature ? ZenTheme.lotusGoldInk : ZenTheme.lineageAmber,
                stroke: ZenTheme.lotusGold,
                callsOut: false,
                action: onOpenGuide
            )
            .accessibilityLabel(isMature ? "Stage \(spec.stage.rawValue) readiness matured" : "Stage \(spec.stage.rawValue) readiness signs")
            .accessibilityHint("Opens the stage guide.")
            .zenPopIn(sitCount)
            .position(stones[sitCount])
        }
        .frame(width: Self.width, height: height)
        .frame(maxWidth: .infinity)
    }

    private var isMature: Bool { !hidesProgress && readiness.isReadyForNextStage }

    private var scenery: some View {
        Image(spec.biomeAssetName)
            .resizable()
            .scaledToFill()
            // The middle of each picture is open ground. The trees, pools and flowers are at the sides.
            .frame(width: 108, height: 108, alignment: spec.stage.rawValue <= 3 ? .leading : .trailing)
            .overlay(Color.black.opacity(colorScheme == .dark ? 0.3 : 0))
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(ZenTheme.cardBg, lineWidth: 5))
            .background(Circle().fill(tone.lip).offset(y: 5))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func symbol(for index: Int, isNext: Bool) -> String {
        if index < sitsDone && !isNext { return "checkmark" }
        return isNext ? "moon.stars.fill" : "leaf.fill"
    }

    private func label(for index: Int, isNext: Bool) -> String {
        let sit = "Stage \(spec.stage.rawValue), sit \(index + 1) of \(sitCount)"
        if hidesProgress { return sit }
        if index < sitsDone { return "\(sit), done" }
        return isNext ? "\(sit), next" : sit
    }
}

/// A soft curve through the stones.
private struct PathTrailLine: Shape {
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for (from, to) in zip(points, points.dropFirst()) {
            let middle = (from.y + to.y) / 2
            path.addCurve(
                to: to,
                control1: CGPoint(x: from.x, y: middle),
                control2: CGPoint(x: to.x, y: middle)
            )
        }
        return path
    }
}

// MARK: - Stone

private struct PathStone: View {
    let symbol: String
    let fill: Color
    let lip: Color
    let ink: Color
    let stroke: Color?
    let callsOut: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var hops = 0

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(ink)
                .frame(width: 74, height: 66)
        }
        .buttonStyle(ZenChunkyButtonStyle(fill: fill, lip: lip, stroke: stroke, radius: 33, depth: 7))
        .background {
            if callsOut {
                RoundedRectangle(cornerRadius: 44, style: .continuous)
                    .strokeBorder(fill.opacity(0.35), lineWidth: 6)
                    .padding(-11)
            }
        }
        .keyframeAnimator(initialValue: StoneHop(), trigger: hops) { stone, hop in
            stone
                .scaleEffect(x: 1 + hop.squash, y: 1 - hop.squash, anchor: .bottom)
                .offset(y: -hop.height)
        } keyframes: { _ in
            KeyframeTrack(\.squash) {
                CubicKeyframe(0.10, duration: 0.14)
                CubicKeyframe(-0.07, duration: 0.16)
                CubicKeyframe(0.07, duration: 0.18)
                SpringKeyframe(0, duration: 0.4, spring: .bouncy)
            }
            KeyframeTrack(\.height) {
                LinearKeyframe(0, duration: 0.14)
                CubicKeyframe(13, duration: 0.17)
                CubicKeyframe(0, duration: 0.17)
            }
        }
        .task(id: callsOut && scenePhase == .active) {
            // A small hop now and then, with long rests between, says "this one is next".
            guard callsOut, !reduceMotion, scenePhase == .active else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3.2))
                guard !Task.isCancelled else { return }
                hops += 1
            }
        }
    }
}

private struct StoneHop {
    var height: CGFloat = 0
    var squash: CGFloat = 0
}
