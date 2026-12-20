import SwiftUI

/// Searchable Pāli Glossary clarifying core meditation terms & lineage distinctions (§5.6 & §11.4).
struct PaliGlossaryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var searchText: String = ""

    private var filteredEntries: [PaliGlossaryEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return PaliGlossary.entries }
        return PaliGlossary.entries.filter {
            $0.term.lowercased().contains(query)
                || $0.meaning.lowercased().contains(query)
                || $0.practiceNote.lowercased().contains(query)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(filteredEntries) { entry in
                        ZenCard(padding: 14) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(entry.term)
                                        .font(ZenTheme.font(.headline, weight: .bold))
                                        .foregroundStyle(ZenTheme.inkPrimary)
                                    Spacer()
                                    Text(entry.pronunciation)
                                        .font(ZenTheme.font(.caption, weight: .semibold))
                                        .foregroundStyle(ZenTheme.inkSecondary)
                                }
                                Text(entry.meaning)
                                    .font(ZenTheme.font(.subheadline, weight: .semibold))
                                    .foregroundStyle(ZenTheme.primaryAction)
                                Text(entry.practiceNote)
                                    .font(ZenTheme.font(.footnote, weight: .medium))
                                    .foregroundStyle(ZenTheme.inkSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(18)
                .duoReadableContainer()
            }
            .background(ZenTheme.parchmentBg.ignoresSafeArea())
            .navigationTitle("Pāli Glossary")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Search terms (pīti, sukha, vasī…)")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .font(ZenTheme.font(.body, weight: .bold))
                }
            }
        }
    }
}
