//
//  SearchBar.swift
//  Mini Khmer Dictionary
//

import SwiftUI

/// Spotlight-style search field pinned to the top of the popover.
struct SearchBar: View {
    @Binding var query: String
    @FocusState.Binding var isFocused: Bool
    let isSearching: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(isFocused ? Color.accentColor : .secondary)
                .accessibilityHidden(true)

            TextField(localized(km: "ស្វែងរកពាក្យ…", en: "Search a word…"), text: $query)
                .textFieldStyle(.plain)
                .font(.app(size: 15))
                .focused($isFocused)
                .accessibilityLabel(localized(km: "ស្វែងរកក្នុងវចនានុក្រមខ្មែរ", en: "Search the Khmer dictionary"))
                .accessibilityHint(localized(km: "វាយអក្សរខ្មែរ រួចចុច Return ដើម្បីចម្លងពាក្យដែលបានជ្រើស", en: "Type Khmer text, then press Return to copy the highlighted word"))

            if isSearching {
                ProgressView()
                    .controlSize(.mini)
                    .transition(.opacity)
                    .accessibilityHidden(true)
            } else if !query.isEmpty {
                Button {
                    query = ""
                    isFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .transition(.scale.combined(with: .opacity))
                .help(localized(km: "សម្អាតប្រអប់ស្វែងរក", en: "Clear the search field"))
                .accessibilityLabel(localized(km: "សម្អាតការស្វែងរក", en: "Clear search"))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: query.isEmpty)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isSearching)
    }
}
