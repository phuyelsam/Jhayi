import SwiftUI

/// Invites someone new to sit the first guided week.
struct FirstWeekCard: View {
    let finished: Set<Int>
    let onOpen: () -> Void

    var body: some View {
        ZenCard {
            VStack(alignment: .leading, spacing: 12) {
                ZenSectionTitle("Your first week")
                Text(finished.count == FirstWeekDay.all.count
                     ? "You’ve sat all seven. Come back to any of them."
                     : "Seven ten-minute sits, guided from bell to bell.")
                    .font(ZenTheme.font(.subheadline, weight: .medium))
                    .foregroundStyle(ZenTheme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: onOpen) {
                    Label("Choose a day", systemImage: "headphones")
                        .font(ZenTheme.font(.subheadline, weight: .bold))
                        .foregroundStyle(ZenTheme.inkPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.zenSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The seven sits. Every day is open, in any order, and tapping one begins it.
struct FirstWeekSheet: View {
    @Bindable var profile: UserProfile
    let finished: Set<Int>
    let onBegin: (FirstWeekDay) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Take them in order or not, one a day or whenever you like. Tap a day to begin.")
                        .font(ZenTheme.font(.subheadline, weight: .medium))
                        .foregroundStyle(ZenTheme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    ZenSectionTitle("Your teacher")
                    ZenSegmentedPicker(
                        selection: $profile.selectedVoiceGuide,
                        options: MeditationVoiceGuide.allCases.map { (value: $0, title: $0.shortName) }
                    )

                    ZenSectionTitle("The seven days")
                    ForEach(FirstWeekDay.all) { dayTile($0) }
                }
                .padding(18)
                .duoReadableContainer()
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .navigationTitle("Your First Week")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .font(ZenTheme.font(.body, weight: .bold))
                }
            }
        }
    }

    private func dayTile(_ day: FirstWeekDay) -> some View {
        let isFinished = finished.contains(day.number)
        return Button {
            onBegin(day)
        } label: {
            HStack(spacing: 12) {
                ZenStepNumber(day.number)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(day.title)
                        .font(ZenTheme.font(.headline, weight: .bold))
                        .foregroundStyle(ZenTheme.inkPrimary)
                    Text(day.summary)
                        .font(ZenTheme.font(.footnote, weight: .medium))
                        .foregroundStyle(ZenTheme.inkSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: isFinished ? "checkmark.circle.fill" : "play.circle.fill")
                    .font(ZenTheme.font(.title2, weight: .bold))
                    .foregroundStyle(isFinished ? ZenTheme.actionInk : ZenTheme.blueInk)
                    .accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(12)
        }
        .buttonStyle(.zenTile(isSelected: false))
        .accessibilityLabel("Day \(day.number), \(day.title). \(day.summary)")
        .accessibilityValue(isFinished ? "Finished" : "")
        .accessibilityHint("Begins this ten-minute sit.")
    }
}
