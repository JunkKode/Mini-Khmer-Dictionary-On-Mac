//
//  DictionaryPopoverView.swift
//  Mini Khmer Dictionary
//

import SwiftUI

/// The Look Up half of the popover: search field, results, and the status bar
/// underneath.
struct DictionaryPopoverView: View {
    @ObservedObject var model: DictionaryModel
    
    @Environment(\.dismissPopover) private var dismissPopover
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var searchFieldIsFocused: Bool
    
    @AppStorage("listWidth") private var listWidth = Self.defaultListWidth
    
    private static let popoverWidth: Double = 620
    private static let defaultListWidth: Double = 268
    private static let minimumDetailWidth: Double = 250
    private static var listWidthRange: ClosedRange<Double> {
        200...(popoverWidth - minimumDetailWidth)
    }
    
    private var animation: Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.22)
    }
    
    var body: some View {
        VStack(spacing: 0) {
            SearchBar(
                query: $model.query,
                isFocused: $searchFieldIsFocused,
                isSearching: model.isSearching
            )
            
            Divider()
            
            if model.query.isEmpty {
                browseBar
                Divider()
            }
            
            HStack(spacing: 0) {
                results
                    .frame(width: listWidth)
                
                ResizeHandle(
                    width: $listWidth,
                    range: Self.listWidthRange,
                    defaultWidth: Self.defaultListWidth
                )
                
                DetailPane(
                    entry: model.selectedEntry,
                    senses: model.senses,
                    followers: model.followers,
                    isSaved: model.selectedEntry.map(model.isSaved) ?? false,
                    onCopyWord: { model.copySelection(includeDefinition: false) },
                    onCopyEntry: { model.copySelection(includeDefinition: true) },
                    onToggleSave: { if let entry = model.selectedEntry { model.toggleSaved(entry) } },
                    onLookUp: { model.lookUp($0) }
                )
                .frame(maxWidth: .infinity)
            }
            .frame(maxHeight: .infinity)
            .overlay(alignment: .bottom) { copyToast }
            
            Divider()
            
            StatusBar(
                resultCount: model.entries.count,
                totalCount: model.totalCount,
                isFiltered: !model.query.isEmpty,
                hasMore: !model.reachedEnd,
                hasSelection: model.selection != nil
            )
        }
        .frame(width: Self.popoverWidth)
        .frame(maxHeight: .infinity)
        .animation(animation, value: model.copyNotice)
        .animation(animation, value: model.selection)
        .task(id: model.query) {
            guard !model.hasCurrentResults else { return }
            try? await Task.sleep(for: .milliseconds(160))
            guard !Task.isCancelled else { return }
            await model.search()
        }
        .task(id: model.selection) {
            await model.loadSenses()
        }
        .task(id: model.focusRequest) {
            searchFieldIsFocused = true
        }
        .task(id: model.listFilter) {
            if model.query.isEmpty { await model.search() }
        }
        .task {
            await model.loadWordOfTheDay()
        }
    }
    
    private var browseBar: some View {
        HStack(spacing: 8) {
            Picker(localized(km: "បង្ហាញ", en: "Show"), selection: $model.listFilter) {
                Text(localized(km: "ទាំងអស់", en: "All")).tag(DictionaryModel.ListFilter.all)
                Text("\(localized(km: "បានរក្សាទុក", en: "Saved"))\(model.saved.isEmpty ? "" : " \(model.saved.count)")").tag(DictionaryModel.ListFilter.saved)
                Text(localized(km: "ថ្មីៗ", en: "Recent")).tag(DictionaryModel.ListFilter.recent)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
            .help(localized(km: "រុករកវចនានុក្រម ពាក្យដែលអ្នកបានរក្សាទុក ឬពាក្យដែលអ្នកបានស្វែងរកថ្មីៗ", en: "Browse the dictionary, the words you saved, or the ones you looked up lately"))
            
            if model.listFilter == .recent, !model.recent.isEmpty {
                Button(localized(km: "សម្អាត", en: "Clear")) { model.clearRecent() }
                    .buttonStyle(.borderless)
                    .font(.app(size: 11))
            }
            
            Spacer(minLength: 4)
            
            if let today = model.wordOfTheDay {
                Button {
                    model.lookUp(today.word)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(.yellow)
                        Text(localized(km: "ពាក្យប្រចាំថ្ងៃ៖", en: "Word of the day:"))
                            .foregroundStyle(.secondary)
                        Text(today.word)
                            .fontWeight(.semibold)
                    }
                    .font(.app(size: 11))
                    .lineLimit(1)
                }
                .buttonStyle(.borderless)
                .help(today.gloss)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
    }
    
    @ViewBuilder
    private var results: some View {
        if let failure = model.failureMessage {
            EmptyStateView(
                title: localized(km: "មិនអាចប្រើវចនានុក្រមបានទេ", en: "Dictionary unavailable"),
                systemImage: "exclamationmark.triangle",
                message: failure
            )
        } else if model.entries.isEmpty {
            if model.isSearching {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel(localized(km: "កំពុងស្វែងរក", en: "Searching"))
            } else if model.query.isEmpty, model.listFilter == .saved {
                EmptyStateView(
                    title: localized(km: "មិនទាន់មានពាក្យដែលបានរក្សាទុក", en: "No saved words"),
                    systemImage: "star",
                    message: localized(km: "ចុច រក្សាទុក លើពាក្យមួយ ដើម្បីទុកវានៅទីនេះ។", en: "Press Save on a word to keep it here.")
                )
            } else if model.query.isEmpty, model.listFilter == .recent {
                EmptyStateView(
                    title: localized(km: "មិនទាន់បានស្វែងរកពាក្យនៅឡើយ", en: "Nothing looked up yet"),
                    systemImage: "clock",
                    message: localized(km: "ពាក្យដែលអ្នកស្វែងរក និងអាន នឹងបង្ហាញនៅទីនេះ។", en: "Words you search for and read appear here.")
                )
            } else if model.query.isEmpty {
                EmptyStateView(
                    title: localized(km: "មិនមានពាក្យត្រូវបានផ្ទុក", en: "No words loaded"),
                    systemImage: "character.book.closed",
                    message: localized(km: "មូលដ្ឋានទិន្នន័យវចនានុក្រមទទេ។", en: "The dictionary database appears to be empty.")
                )
            } else {
                EmptyStateView(
                    title: localized(km: "រកមិនឃើញលទ្ធផល", en: "No matches"),
                    systemImage: "magnifyingglass",
                    message: localized(km: "គ្មានពាក្យណាក្នុងវចនានុក្រមត្រូវនឹង “\(model.query)” ទេ។", en: "Nothing in the dictionary matches “\(model.query)”.")
                )
            }
        } else {
            entryList
        }
    }
    
    private var entryList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    if model.isShowingSimilar {
                        Text(localized(km: "គ្មានពាក្យដូចគ្នាទាំងស្រុងទេ — តើអ្នកចង់មានន័យថា៖", en: "No exact match — did you mean:"))
                            .font(.app(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                    }
                    ForEach(model.entries) { entry in
                        EntryRowView(
                            entry: entry,
                            isSelected: entry.id == model.selection,
                            showsRomanization: model.isRomanizedQuery,
                            onSelect: { model.select(entry) },
                            onCopyWord: { model.copy(entry) }
                        )
                        .id(entry.id)
                        .task { await model.loadMore(after: entry) }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }
            .scrollIndicators(.automatic)
            .task(id: model.selection) {
                guard let selection = model.selection else { return }
                withAnimation(animation) {
                    proxy.scrollTo(selection, anchor: .center)
                }
            }
        }
    }
    
    @ViewBuilder
    private var copyToast: some View {
        if let notice = model.copyNotice {
            CopyToastView(notice: notice)
                .padding(.bottom, 10)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

#Preview {
    DictionaryPopoverView(model: DictionaryModel())
}
