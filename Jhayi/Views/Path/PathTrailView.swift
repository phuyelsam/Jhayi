import SwiftUI

/// The six stages as places along a winding path. All of them are open, in any order, and nothing on the path counts
/// toward the next one. Zenny stands at the stage the meditator has chosen.
struct StageTrail: View {
    let activeStage: JhanaStage
    let onOpen: (JhanaStageCurriculum) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let stages = CurriculumCatalog.stages
        VStack(spacing: 0) {
            ForEach(Array(stages.enumerated()), id: \.element.id) { index, spec in
                StagePlace(
                    spec: spec,
                    isActive: spec.stage == activeStage,
                    isOnLeft: dynamicTypeSize >= .xxLarge || index.isMultiple(of: 2),
                    isStraight: dynamicTypeSize >= .xxLarge,
                    isFirst: index == 0,
                    isLast: index == stages.count - 1,
                    onOpen: { onOpen(spec) }
                )
            }
        }
    }
}

private struct StagePlace: View {
    let spec: JhanaStageCurriculum
    let isActive: Bool
    let isOnLeft: Bool
    let isStraight: Bool
    let isFirst: Bool
    let isLast: Bool
    let onOpen: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    private static let side: CGFloat = 112
    private var tone: ZenTone { .stage(spec.stage.rawValue) }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 18) {
                if isOnLeft {
                    landmark
                    words(alignment: .leading)
                } else {
                    words(alignment: .trailing)
                    landmark
                }
            }
            .padding(.vertical, 24)
            .background {
                StageTrailLine(
                    landmarkX: isOnLeft ? Self.side / 2 : nil,
                    side: Self.side,
                    isStraight: isStraight,
                    startsHere: isFirst,
                    endsHere: isLast
                )
                .stroke(ZenTheme.cardBorder, style: StrokeStyle(lineWidth: 14, lineCap: .round))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(StagePlaceButtonStyle())
        .accessibilityLabel("Stage \(spec.stage.rawValue), \(spec.stage.shortTitle)")
        .accessibilityValue(isActive ? "You are here" : "")
        .accessibilityHint("Opens this stage. You can sit here or make it your stage.")
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private var landmark: some View {
        Image(spec.biomeAssetName)
            .resizable()
            .scaledToFill()
            // The middle of each picture is open ground. The trees, pools and flowers are at the sides.
            .frame(width: Self.side, height: Self.side, alignment: spec.stage.rawValue <= 3 ? .leading : .trailing)
            .overlay(Color.black.opacity(colorScheme == .dark ? 0.3 : 0))
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(isActive ? tone.fill : ZenTheme.cardBg, lineWidth: 7))
            .background(Circle().fill(tone.lip).offset(y: 6))
            .overlay(alignment: .bottomTrailing) {
                if isActive { ZennyMarker().offset(x: 8, y: 10) }
            }
            .zenPopIn(spec.stage.rawValue)
    }

    private func words(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 3) {
            Text(isActive ? "You are here" : "Stage \(spec.stage.rawValue)")
                .font(ZenTheme.font(.caption, weight: .heavy))
                .foregroundStyle(isActive ? ZenTheme.actionInk : ZenTheme.inkSecondary)
            Text(spec.stage.shortTitle)
                .font(ZenTheme.font(.headline, weight: .heavy))
                .foregroundStyle(ZenTheme.inkPrimary)
            Text(spec.recommendedDurationRange)
                .font(ZenTheme.font(.caption, weight: .semibold))
                .foregroundStyle(ZenTheme.inkSecondary)
        }
        .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .trailing)
    }
}

private struct StagePlaceButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.55), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, isPressed in isPressed }
    }
}

/// One row's share of the path. Rows meet in the middle, so each can be as tall as its text needs.
private struct StageTrailLine: Shape {
    /// `nil` puts the landmark on the right.
    let landmarkX: CGFloat?
    let side: CGFloat
    let isStraight: Bool
    let startsHere: Bool
    let endsHere: Bool

    func path(in rect: CGRect) -> Path {
        let landmark = CGPoint(x: landmarkX ?? rect.maxX - side / 2, y: rect.midY)
        let meetingX = isStraight ? landmark.x : rect.midX
        var path = Path()
        for (isDrawn, y) in [(!startsHere, rect.minY), (!endsHere, rect.maxY)] where isDrawn {
            path.move(to: CGPoint(x: meetingX, y: y))
            path.addCurve(
                to: landmark,
                control1: CGPoint(x: meetingX + (landmark.x - meetingX) * 0.5, y: y + (landmark.y - y) * 0.12),
                control2: CGPoint(x: landmark.x, y: y + (landmark.y - y) * 0.45)
            )
        }
        return path
    }
}

/// Zenny's face at the chosen stage, with a small hop now and then.
private struct ZennyMarker: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var hops = 0

    var body: some View {
        ZennyMascotView(mood: .portrait, size: 52)
            .keyframeAnimator(initialValue: MarkerHop(), trigger: hops) { marker, hop in
                marker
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
                    CubicKeyframe(12, duration: 0.17)
                    CubicKeyframe(0, duration: 0.17)
                }
            }
            .task(id: scenePhase) {
                guard !reduceMotion, scenePhase == .active else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(4))
                    guard !Task.isCancelled else { return }
                    hops += 1
                }
            }
    }
}

private struct MarkerHop {
    var height: CGFloat = 0
    var squash: CGFloat = 0
}

// MARK: - Current Stage

/// The stage the meditator has chosen, with everything needed to sit, study it or choose another.
struct CurrentStageCard: View {
    let spec: JhanaStageCurriculum
    let onSit: () -> Void
    let onOpenGuide: () -> Void
    let onChooseStage: () -> Void

    var body: some View {
        let tone = ZenTone.stage(spec.stage.rawValue)
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("You’re practicing stage \(spec.stage.rawValue)")
                    .font(ZenTheme.font(.caption, weight: .heavy))
                Text(spec.stage.shortTitle)
                    .font(ZenTheme.font(.title2, weight: .heavy))
                    .accessibilityAddTraits(.isHeader)
                Text("\(spec.paliTitle) · \(spec.recommendedDurationRange)")
                    .font(ZenTheme.font(.footnote, weight: .semibold))
            }
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)

            ZenPrimaryButton(
                title: "Sit Now",
                systemImage: "moon.stars.fill",
                color: ZenTheme.lotusGold,
                bevelColor: ZenTheme.lotusGoldBevel,
                textColor: ZenTheme.lotusGoldInk,
                action: onSit
            )
            secondaryButton("Protocol & Vasī", systemImage: "book.closed.fill", action: onOpenGuide)
            secondaryButton("Stay or move on?", systemImage: "signpost.right.fill", action: onChooseStage)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .zenRaised(fill: tone.fill, lip: tone.lip, radius: 22, depth: 6)
    }

    private func secondaryButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(ZenTheme.font(.subheadline, weight: .bold))
                .foregroundStyle(ZenTheme.inkPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(ZenChunkyButtonStyle(fill: ZenTheme.cardBg, lip: ZenTheme.cardBorder, radius: 14, depth: 4))
    }
}

// MARK: - Choosing a Stage

/// A quiet self-check. It shows what practitioners tend to notice and what this meditator has noted, then leaves the
/// choice entirely to them. Staying, moving on, skipping ahead and going back are all equal.
struct StageChoiceSheet: View {
    let current: JhanaStage
    let practice: StagePracticeSummary
    let onChoose: (JhanaStage) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var choice: JhanaStage

    init(current: JhanaStage, practice: StagePracticeSummary, onChoose: @escaping (JhanaStage) -> Void) {
        self.current = current
        self.practice = practice
        self.onChoose = onChoose
        _choice = State(initialValue: current)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        ZennySays(glanceTrigger: choice.rawValue) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Only you can tell")
                                    .font(ZenTheme.font(.headline, weight: .bold))
                                    .foregroundStyle(ZenTheme.inkPrimary)
                                Text("The stages are a map, not a test. Stay as long as you like, move on, or come back.")
                                    .font(ZenTheme.font(.subheadline, weight: .medium))
                                    .foregroundStyle(ZenTheme.inkSecondary)
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }

                        signsCard
                        if !practice.notedSigns.isEmpty { notedCard }

                        ZenSectionTitle("Where would you like to practice?")
                        ForEach(JhanaStage.allCases) { stageTile($0) }

                        Text("If you have a teacher, their eye helps here too.")
                            .font(ZenTheme.font(.footnote, weight: .medium))
                            .foregroundStyle(ZenTheme.inkSecondary)
                    }
                    .padding(18)
                    .duoReadableContainer()
                }

                VStack(spacing: 6) {
                    Divider().overlay(ZenTheme.cardBorder)
                    ZenPrimaryButton(
                        title: choice == current ? "Stay in Stage \(current.rawValue)" : "Move to Stage \(choice.rawValue)"
                    ) {
                        if choice != current { onChoose(choice) }
                        dismiss()
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                    .duoReadableContainer()
                }
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .navigationTitle("Your Stage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .font(ZenTheme.font(.body, weight: .bold))
                }
            }
        }
        .presentationSizing(.page)
    }

    private var signsCard: some View {
        ZenCard {
            VStack(alignment: .leading, spacing: 10) {
                ZenSectionTitle("What people often notice in stage \(current.rawValue)")
                ForEach(CurriculumCatalog.curriculum(for: current).readinessToAdvance, id: \.self) { sign in
                    leafRow(sign)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var notedCard: some View {
        ZenCard(backgroundColor: ZenTheme.cardTinted) {
            VStack(alignment: .leading, spacing: 10) {
                ZenSectionTitle("What you’ve noted here")
                ForEach(practice.notedSigns, id: \.self) { leafRow($0) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func leafRow(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "leaf.fill")
                .font(ZenTheme.font(.caption))
                .foregroundStyle(ZenTheme.actionInk)
                .padding(.top, 3)
                .accessibilityHidden(true)
            Text(text)
                .font(ZenTheme.font(.subheadline, weight: .medium))
                .foregroundStyle(ZenTheme.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func stageTile(_ stage: JhanaStage) -> some View {
        let isChosen = choice == stage
        return Button {
            choice = stage
        } label: {
            HStack(spacing: 12) {
                Text("\(stage.rawValue)")
                    .font(ZenTheme.font(.headline, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(8)
                    .frame(minWidth: 40, minHeight: 40)
                    .background(Circle().fill(ZenTone.stage(stage.rawValue).fill))
                VStack(alignment: .leading, spacing: 2) {
                    Text(stage.shortTitle)
                        .font(ZenTheme.font(.subheadline, weight: .bold))
                        .foregroundStyle(ZenTheme.inkPrimary)
                    if stage == current {
                        Text("You are here")
                            .font(ZenTheme.font(.caption, weight: .bold))
                            .foregroundStyle(ZenTheme.actionInk)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                    .font(ZenTheme.font(.title2, weight: .bold))
                    .foregroundStyle(isChosen ? ZenTheme.actionInk : ZenTheme.cardBorder)
                    .accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(12)
        }
        .buttonStyle(.zenTile(isSelected: isChosen))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
