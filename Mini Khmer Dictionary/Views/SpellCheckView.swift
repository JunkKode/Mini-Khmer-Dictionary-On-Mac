//
//  SpellCheckView.swift
//  Mini Khmer Dictionary
//

import SwiftUI

/// The Check Spelling half of the popover: an editor on top, the issues found
/// below it, and the fixes for the highlighted one beside them.
struct SpellCheckView: View {
    @ObservedObject var model: SpellCheckModel
    /// Used to look a word up in the other half of the popover.
    let onLookUp: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            SpellCheckTextView(
                text: $model.text,
                issues: model.currentIssues,
                selection: model.selection,
                focusRequest: model.focusRequest,
                caretRequest: model.caretRequest,
                hasCompletion: model.completion != nil,
                onSelectIssue: { model.selection = $0 },
                onCaretMove: { model.caretDidMove(to: $0, in: $1) },
                onAcceptCompletion: { model.acceptCompletion() }
            )
            .overlay(alignment: .topLeading) { placeholder }
            .frame(height: 190)

            if let completion = model.completion {
                CompletionStrip(completion: completion, onChoose: { model.acceptCompletion($0) })
                    .transition(.opacity)
            }

            Divider()

            HStack(spacing: 0) {
                issueList
                    .frame(width: 240)
                Divider()
                IssueDetail(
                    issue: model.selectedIssue,
                    onApply: { suggestion, issue in model.apply(suggestion, to: issue) },
                    onLookUp: onLookUp,
                    onLearn: model.learn,
                    onIgnore: model.ignore
                )
                .frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity)

            Divider()

            footer
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: model.selection)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: model.completion)
        .task(id: model.text) {
            guard model.checkedText != model.text else { return }
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await model.check()
        }
    }

    @ViewBuilder
    private var placeholder: some View {
        if model.text.isEmpty {
            Text(localized(km: "វាយ ឬបិទភ្ជាប់អត្ថបទខ្មែរដើម្បីពិនិត្យ", en: "Type or paste Khmer text to check"))
                .font(.app(size: 16))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 15)
                .padding(.vertical, 10)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    // MARK: - Issues

    @ViewBuilder
    private var issueList: some View {
        if let failure = model.failureMessage {
            EmptyStateView(title: localized(km: "មិនអាចពិនិត្យអក្ខរាវិរុទ្ធបានទេ", en: "Can't check spelling"), systemImage: "exclamationmark.triangle", message: failure)
        } else if model.text.isEmpty {
            EmptyStateView(
                title: localized(km: "គ្មានអត្ថបទត្រូវពិនិត្យ", en: "Nothing to check"),
                systemImage: "text.badge.checkmark",
                message: localized(km: "ជ្រើសអត្ថបទខ្មែរក្នុងកម្មវិធីណាមួយ រួចជ្រើស Services › Check Khmer Spelling ឬបិទភ្ជាប់នៅទីនេះ។", en: "Select Khmer text in any app and choose Services › Check Khmer Spelling, or paste it here.")
            )
        } else if model.currentIssues.isEmpty {
            if model.isChecking || model.checkedText != model.text {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel(localized(km: "កំពុងពិនិត្យ", en: "Checking"))
            } else {
                EmptyStateView(
                    title: localized(km: "រកមិនឃើញកំហុសទេ", en: "No problems found"),
                    systemImage: "checkmark.circle",
                    message: localized(km: "ពាក្យខ្មែរទាំងអស់មាននៅក្នុងវចនានុក្រម។", en: "Every Khmer word is in the dictionary.")
                )
            }
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(model.currentIssues) { issue in
                            IssueRow(issue: issue, isSelected: issue.id == model.selection)
                                .id(issue.id)
                                .onTapGesture { model.selection = issue.id }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                }
                .task(id: model.selection) {
                    guard let selection = model.selection else { return }
                    proxy.scrollTo(selection, anchor: .center)
                }
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 10) {
            Text(summary)
                .font(.app(size: 11))
                .foregroundStyle(.secondary)
                .accessibilityLabel(summary)

            Spacer(minLength: 6)

            Button(localized(km: "បិទភ្ជាប់", en: "Paste"), action: model.paste)
                .help(localized(km: "ជំនួសអត្ថបទដោយអ្វីដែលមានក្នុងក្តារតម្បៀតខ្ទាស់", en: "Replace the text with what's on the clipboard"))
            Button(localized(km: "សម្អាត", en: "Clear"), action: model.clear)
                .disabled(model.text.isEmpty)
            Button(model.didCopy ? localized("common.copied") : localized(km: "ចម្លងអត្ថបទ", en: "Copy Text"), action: model.copyText)
                .disabled(model.text.isEmpty)
                .help(localized(km: "ចម្លងអត្ថបទដែលបានកែតម្រូវ", en: "Copy the corrected text"))
        }
        .buttonStyle(.borderless)
        .font(.app(size: 11))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }

    private var summary: String {
        guard !model.text.isEmpty else { return localized("tab.check") }
        guard model.checkedText == model.text else { return localized("settings.update.checking") }
        let count = model.issues.count
        return count == 0
            ? localized(km: "គ្មានកំហុស", en: "No problems")
            : localized(km: "\(count) កំហុស", en: "\(count) problem\(count == 1 ? "" : "s")")
    }
}

// MARK: - Rows

private extension SpellingIssue.Kind {
    var color: Color {
        switch self {
        case .unknown, .soundAlike: .red
        case .typingOrder, .variant: .orange
        }
    }

    var title: String {
        switch self {
        case .unknown: localized(km: "មិនមានក្នុងវចនានុក្រម", en: "Not in the dictionary")
        case .soundAlike: localized(km: "អក្សរសូរដូចគ្នាត្រូវបានច្រឡំ", en: "Similar letters mixed up")
        case .typingOrder: localized(km: "វាយខុសលំដាប់អក្សរ", en: "Typed in the wrong order")
        case .variant: localized(km: "អក្ខរាវិរុទ្ធខុសគ្នាក្នុងវចនានុក្រម", en: "Different spelling in the dictionary")
        }
    }

    var explanation: String {
        switch self {
        case .unknown:
            localized(km: "អាចជាកំហុសវាយអក្សរ ឬជាឈ្មោះ ឬពាក្យថ្មីដែលមិនមានក្នុងវចនានុក្រម។ សូមបន្ថែមវា ប្រសិនបើត្រឹមត្រូវ។", en: "It may be a typo, or a name or new word the dictionary doesn't have. Add it if it's correct.")
        case .soundAlike:
            localized(km: "អក្សរដែលមានសូរ ឬរូបរាងស្រដៀងគ្នាអាចត្រូវបានវាយច្រឡំ — ដូចជា ា/ៀ, ូ/ោ, ៃ/ៅ, ្ដ/្ត, ំ/ម ឬ ក/គ។ សូមបន្ថែមវា ប្រសិនបើត្រឹមត្រូវ។", en: "Letters that sound or look the same were probably swapped — like ា/ៀ, ូ/ោ, ៃ/ៅ, ្ដ/្ត, ំ/ម or ក/គ. Add it if it's correct.")
        case .typingOrder:
            localized(km: "អក្សរត្រឹមត្រូវ ប៉ុន្តែត្រូវបានវាយខុសលំដាប់យូនីកូដខ្មែរស្តង់ដារ។ វាអាចមើលទៅត្រឹមត្រូវ ប៉ុន្តែមិនអាចស្វែងរក ឬតម្រៀបបានទេ។", en: "The letters are right but were typed in a different order than standard Khmer encoding. It can look correct yet fail to search, sort or match.")
        case .variant:
            localized(km: "វចនានុក្រមសម្តេចជួន ណាត សរសេរពាក្យនេះខុសគ្នា — ជាញឹកញាប់ ្ដ ជំនួស ្ត ឬ ឱ ជំនួស ឲ។", en: "The Chuon Nath dictionary spells this word differently — often ្ដ where keyboards type ្ត, or ឱ for ឲ.")
        }
    }
}

private struct IssueRow: View {
    let issue: SpellingIssue
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(issue.kind.color)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)

            // Khmer subscripts hang well below the baseline; leave them room.
            VStack(alignment: .leading, spacing: 5) {
                Text(issue.word)
                    .font(.app(size: 14, weight: .medium))
                    .lineLimit(1)
                Text(issue.suggestions.first.map { "→ \($0)" } ?? issue.kind.title)
                    .font(.app(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.18) : .clear)
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(issue.word), \(issue.kind.title)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

private struct IssueDetail: View {
    let issue: SpellingIssue?
    let onApply: (String, SpellingIssue) -> Void
    let onLookUp: (String) -> Void
    let onLearn: (SpellingIssue) -> Void
    let onIgnore: (SpellingIssue) -> Void

    var body: some View {
        Group {
            if let issue {
                content(for: issue)
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.primary.opacity(0.035))
    }

    private func content(for issue: SpellingIssue) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(issue.word)
                        .font(.app(size: 19, weight: .semibold))
                        .textSelection(.enabled)
                    Label(issue.kind.title, systemImage: "exclamationmark.circle.fill")
                        .font(.app(size: 11, weight: .medium))
                        .foregroundStyle(issue.kind.color)
                    Text(issue.kind.explanation)
                        .font(.app(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if issue.suggestions.isEmpty {
                    Text(localized(km: "គ្មានពាក្យស្រដៀងក្នុងវចនានុក្រមទេ។", en: "No close matches in the dictionary."))
                        .font(.app(size: 12))
                        .foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(localized(km: "ជំនួសដោយ", en: "Replace with"))
                            .font(.app(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                        ForEach(issue.suggestions, id: \.self) { suggestion in
                            SuggestionButton(
                                word: suggestion,
                                onApply: { onApply(suggestion, issue) },
                                onLookUp: { onLookUp(suggestion) }
                            )
                        }
                    }
                }

                HStack(spacing: 12) {
                    Button(localized(km: "បន្ថែមទៅវចនានុក្រម", en: "Add to Dictionary")) { onLearn(issue) }
                        .help(localized(km: "ឈប់ដាក់សញ្ញាកំហុសពាក្យនេះ ទាំងពេលនេះ និងពេលក្រោយ", en: "Stop flagging this word, now and in future"))
                    Button(localized(km: "រំលង", en: "Ignore")) { onIgnore(issue) }
                        .help(localized(km: "ឈប់ដាក់សញ្ញាកំហុសពាក្យនេះរហូតដល់បិទកម្មវិធី", en: "Stop flagging this word until the app quits"))
                }
                .buttonStyle(.borderless)
                .font(.app(size: 12))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
        }
    }
}

private struct SuggestionButton: View {
    let word: String
    let onApply: () -> Void
    let onLookUp: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onApply) {
                Text(word)
                    .font(.app(size: 15))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(localized(km: "ជំនួសដោយ \(word)", en: "Replace with \(word)"))
            .accessibilityLabel(localized(km: "ជំនួសដោយ \(word)", en: "Replace with \(word)"))

            Button(action: onLookUp) {
                Image(systemName: "character.book.closed")
                    .font(.app(size: 11))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(localized(km: "ស្វែងរក \(word)", en: "Look up \(word)"))
            .accessibilityLabel(localized(km: "ស្វែងរក \(word)", en: "Look up \(word)"))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(isHovering ? 0.09 : 0.05))
        )
        .onHover { isHovering = $0 }
    }
}

/// Suggestions for the word being typed (or the next word), under the
/// editor. Tab takes the first; a click takes any.
private struct CompletionStrip: View {
    let completion: KhmerCompleter.Completion
    let onChoose: (String) -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: completion.isPrediction ? "text.append" : "text.cursor")
                .font(.app(size: 10))
                .foregroundStyle(.tertiary)
                .help(completion.isPrediction
                      ? localized(km: "ពាក្យដែលជាញឹកញាប់មកបន្ទាប់", en: "Words that often come next")
                      : localized(km: "បំពេញពាក្យដែលអ្នកកំពុងវាយ", en: "Finish the word you're typing"))
            ForEach(Array(completion.words.enumerated()), id: \.offset) { index, word in
                Button {
                    onChoose(word)
                } label: {
                    HStack(spacing: 4) {
                        Text(word).font(.app(size: 14))
                        if index == 0 {
                            Text("⇥")
                                .font(.app(size: 9, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(index == 0 ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.06))
                    )
                }
                .buttonStyle(.plain)
                .help(index == 0 ? localized(km: "ចុច Tab ដើម្បីបញ្ចូល", en: "Tab to insert") : localized(km: "ចុចដើម្បីបញ្ចូល", en: "Click to insert"))
            }
            Spacer(minLength: 0)
            Text(localized(km: "ចុច esc ដើម្បីលាក់", en: "esc to hide"))
                .font(.app(size: 10))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color.primary.opacity(0.03))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(localized(km: "ពាក្យណែនាំ", en: "Word suggestions"))
    }
}
