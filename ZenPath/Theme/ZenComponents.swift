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
