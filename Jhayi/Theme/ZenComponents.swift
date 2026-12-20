import SwiftUI

// MARK: - Calm Tactile Button (Replaces Third-Party Branded Button)

private struct ZenTactileButtonStyle: ButtonStyle {
    let color: Color
    let bevelColor: Color
    let textColor: Color
    let borderColor: Color?
    let isDisabled: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && !isDisabled
        configuration.label
            .foregroundStyle(isDisabled ? ZenTheme.inkSecondary : textColor)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isDisabled ? ZenTheme.subtleSurface : color)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(borderColor ?? (isDisabled ? ZenTheme.cardBorder : Color.white.opacity(0.18)), lineWidth: 1.5)
                    )
            )
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isDisabled ? ZenTheme.cardBorder : bevelColor)
                    .offset(y: pressed ? 1 : 4)
            )
            .offset(y: pressed ? 3 : 0)
            .padding(.bottom, 4)
            .animation(reduceMotion ? nil : .interactiveSpring(response: 0.16, dampingFraction: 0.72), value: pressed)
    }
}

struct ZenPrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    var color: Color = ZenTheme.primaryAction
    var bevelColor: Color = ZenTheme.primaryBevel
    var textColor: Color = .white
    var borderColor: Color? = nil
    var isDisabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button {
            guard !isDisabled else { return }
            action()
        } label: {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(ZenTheme.font(.body, weight: .bold))
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(ZenTheme.font(.headline, weight: .bold))
                    .multilineTextAlignment(.center)
            }
        }
        .buttonStyle(ZenTactileButtonStyle(
            color: color,
            bevelColor: bevelColor,
            textColor: textColor,
            borderColor: borderColor,
            isDisabled: isDisabled
        ))
        .disabled(isDisabled)
    }
}

/// Interactive press-and-hold tactile button used for optional haptic breath sync in Breath Lab.
struct HoldToBreatheButton: View {
    let title: String
    @Binding var isHolding: Bool
    let onHoldChanged: (Bool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isHolding ? "lungs.fill" : "wind")
                .font(ZenTheme.font(.body, weight: .bold))
                .accessibilityHidden(true)
            Text(title)
                .font(ZenTheme.font(.headline, weight: .bold))
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isHolding ? ZenTheme.tranquilBlue.opacity(0.92) : ZenTheme.tranquilBlue)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.white.opacity(isHolding ? 0.4 : 0.2), lineWidth: 1.5)
                )
        )
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(ZenTheme.tranquilBevel)
                .offset(y: isHolding ? 1 : 4)
        )
        .offset(y: isHolding ? 3 : 0)
        .padding(.bottom, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint("Press and hold to feel gentle breath rhythm haptics.")
        .accessibilityAddTraits(.isButton)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isHolding {
                        if reduceMotion {
                            isHolding = true
                        } else {
                            withAnimation(.interactiveSpring(response: 0.15, dampingFraction: 0.7)) {
                                isHolding = true
                            }
                        }
                        onHoldChanged(true)
                    }
                }
                .onEnded { _ in
                    if isHolding {
                        if reduceMotion {
                            isHolding = false
                        } else {
                            withAnimation(.interactiveSpring(response: 0.15, dampingFraction: 0.7)) {
                                isHolding = false
                            }
                        }
                        onHoldChanged(false)
                    }
                }
        )
    }
}

// MARK: - Warm Adaptive Card Container

struct ZenCard<Content: View>: View {
    var padding: CGFloat = 16
    var backgroundColor: Color = ZenTheme.cardBg
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(backgroundColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(ZenTheme.cardBorder, lineWidth: 1.25)
                    )
                    .shadow(color: ZenTheme.cardShadow.opacity(0.35), radius: 0, x: 0, y: 2)
            )
    }
}

// MARK: - Accessible Status Pill

struct StatusPill: View {
    let icon: String
    let iconColor: Color
    let text: String
    var accessibilityDescription: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(ZenTheme.font(.caption, weight: .bold))
                .foregroundStyle(iconColor)
                .accessibilityHidden(true)
            Text(text)
                .font(ZenTheme.font(.caption, weight: .bold))
                .foregroundStyle(ZenTheme.inkPrimary)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(ZenTheme.cardBg)
                .overlay(
                    Capsule()
                        .stroke(ZenTheme.cardBorder, lineWidth: 1.25)
                )
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityDescription ?? text)
    }
}

// MARK: - Honest Empty State Card

struct EmptyPracticeCard: View {
    let title: String
    let message: String
    var buttonTitle: String? = nil
    var onAction: (() -> Void)? = nil

    var body: some View {
        ZenCard(backgroundColor: ZenTheme.cardTinted) {
            VStack(spacing: 12) {
                ZennyMascotView(mood: .idle, size: 78)
                Text(title)
                    .font(ZenTheme.font(.headline, weight: .bold))
                    .foregroundStyle(ZenTheme.inkPrimary)
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(ZenTheme.font(.subheadline, weight: .medium))
                    .foregroundStyle(ZenTheme.inkSecondary)
                    .multilineTextAlignment(.center)
                if let buttonTitle, let onAction {
                    ZenPrimaryButton(title: buttonTitle, systemImage: "moon.stars.fill") {
                        onAction()
                    }
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

// MARK: - iPhone Duo & Wide-Display Adaptive Layout Primitives

extension View {
    /// Centers single-column reading and setup views at a comfortable readable width on
    /// unfolded iPhone Duo (`669×951` / `951×669`), landscape iPhones, and iPads, while
    /// keeping standard portrait phones identical and outer backgrounds edge-to-edge.
    func duoReadableContainer(maxWidth: CGFloat = 680) -> some View {
        self
            .frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
    }
}

/// Layout metrics supplied to `DuoAdaptiveSplitPane` children so full-screen meditation and
/// breathwork players scale cleanly across folded iPhone Duo (`466×678`), landscape (`678×466`),
/// unfolded inner displays (`669×951` / `951×669`), and half-folded hinge postures.
struct DuoPaneLayoutMetrics: Equatable, Sendable {
    let availableSize: CGSize
    let isLandscape: Bool
    let isCompactHeight: Bool
    let isHingeSplit: Bool

    var centerpieceScale: CGFloat {
        if isHingeSplit || isLandscape {
            return min(1.0, max(0.60, (availableSize.height - 96) / 250))
        }
        if isCompactHeight {
            return 0.74
        }
        return 1.0
    }
}

/// Two-pane adaptive container for full-screen eyes-closed sits and breathwork:
/// - On iOS 27.1+ with an active hardware fold/hinge division (`ReservedRegion.Kind.division`),
///   uses native `ArrangementView(...).arrangementViewStyle(.split)` so visual focus and tactile
///   controls sit cleanly on opposite sides of the hinge.
/// - In flat landscape (`width > height`), arranges primary focus beside scrollable controls so
///   nothing clips on compact heights (e.g. folded iPhone Duo landscape `678×466` pt).
/// - In flat portrait, stacks vertically with compact-height scaling and size-based scroll fallback.
struct DuoAdaptiveSplitPane<Primary: View, Secondary: View>: View {
    @ViewBuilder let primary: (DuoPaneLayoutMetrics) -> Primary
    @ViewBuilder let secondary: (DuoPaneLayoutMetrics) -> Secondary

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let isLandscape = size.width > size.height * 1.08
            let isCompactHeight = size.height < 640
            let hasHingeDivision: Bool = {
                if #available(iOS 27.1, *) {
                    return !proxy.reservedRegions(kind: .division).isEmpty
                }
                return false
            }()
            let metrics = DuoPaneLayoutMetrics(
                availableSize: size,
                isLandscape: isLandscape,
                isCompactHeight: isCompactHeight,
                isHingeSplit: hasHingeDivision
            )

            Group {
                if #available(iOS 27.1, *), hasHingeDivision {
                    ArrangementView {
                        primary(metrics)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } secondary: {
                        ScrollView(showsIndicators: false) {
                            secondary(metrics)
                                .duoReadableContainer(maxWidth: 560)
                                .padding(.vertical, 8)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .arrangementViewStyle(.split)
                } else if isLandscape {
                    HStack(alignment: .center, spacing: 14) {
                        primary(metrics)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 10) {
                                Spacer(minLength: 0)
                                secondary(metrics)
                                Spacer(minLength: 0)
                            }
                            .frame(maxWidth: 460)
                            .frame(maxWidth: .infinity, minHeight: max(0, size.height - 8))
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .duoReadableContainer(maxWidth: 920)
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: isCompactHeight ? 8 : 12) {
                            primary(metrics)
                            Spacer(minLength: 4)
                            secondary(metrics)
                        }
                        .duoReadableContainer(maxWidth: 620)
                        .frame(minHeight: size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
            .frame(width: size.width, height: size.height)
        }
    }
}
