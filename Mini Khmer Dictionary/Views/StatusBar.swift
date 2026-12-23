//
//  StatusBar.swift
//  Mini Khmer Dictionary
//

import AppKit
import SwiftUI

/// The strip along the bottom: how many words are showing, the key hints, and
/// the way out of the app.
struct StatusBar: View {
    let resultCount: Int
    let totalCount: Int
    let isFiltered: Bool
    let hasMore: Bool
    let hasSelection: Bool

    @Environment(\.dismissPopover) private var dismissPopover

    var body: some View {
        HStack(spacing: 8) {
            Text(countText)
                .font(.app(size: 11))
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
                .accessibilityLabel(countText)

            Spacer(minLength: 6)

            if hasSelection {
                KeyHint(keys: "\u{23CE}", label: localized(km: "ចម្លង", en: "Copy"))
                KeyHint(keys: "\u{2318}\u{23CE}", label: localized(km: "ចម្លងទាំងអស់", en: "Copy entry"))
            } else {
                KeyHint(keys: "\u{2191}\u{2193}", label: localized(km: "រុករក", en: "Navigate"))
            }

            Button {
                dismissPopover()
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.app(size: 11))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(localized("menu.quit"))
            .accessibilityLabel(localized("menu.quit"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }

    private var countText: String {
        guard totalCount > 0 else { return localized(km: "កំពុងផ្ទុក…", en: "Loading…") }
        guard isFiltered else { return localized(km: "\(totalCount.formatted()) ពាក្យ", en: "\(totalCount.formatted()) words") }
        // More pages are fetched as the list scrolls, so the count is a floor.
        if hasMore { return localized(km: "\(resultCount)+ លទ្ធផល", en: "\(resultCount)+ matches") }
        return localized(km: "\(resultCount) លទ្ធផល", en: "\(resultCount) match\(resultCount == 1 ? "" : "es")")
    }
}

/// A keycap plus its meaning, e.g. ⏎ Copy.
struct KeyHint: View {
    let keys: String
    let label: String

    var body: some View {
        HStack(spacing: 3) {
            Text(keys)
                .font(.app(size: 10, weight: .semibold))
                .padding(.horizontal, 4)
                .frame(minWidth: 18, minHeight: 15)
                .background(
                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        .fill(Color.primary.opacity(0.08))
                )
            Text(label)
                .font(.app(size: 10))
        }
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}
