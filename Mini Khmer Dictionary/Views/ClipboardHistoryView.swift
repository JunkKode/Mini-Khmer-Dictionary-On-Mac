//
//  ClipboardHistoryView.swift
//  Mini Khmer Dictionary
//

import Combine
import SwiftUI

/// What the clipboard popup is showing: the filter, the search and the
/// highlighted row. Kept apart from the history so key presses handled by
/// the panel can move the highlight.
@MainActor
final class ClipboardPanelState: ObservableObject {
    enum Filter: Hashable { case all, favorites }

    @Published var filter: Filter = .all
    @Published var search = ""
    @Published var selection: ClipboardItem.ID?
    @Published var canPaste = SelectionReader.hasPermission
    /// Bumped to put the cursor in the search field.
    @Published private(set) var focusRequest = 0

    let history: ClipboardHistory

    init(history: ClipboardHistory) {
        self.history = history
    }

    func reset() {
        filter = .all
        search = ""
        canPaste = SelectionReader.hasPermission
        selection = visibleItems.first?.id
    }

    /// Puts the cursor in the search field once the panel has the keyboard.
    func focusSearch() {
        focusRequest += 1
    }

    var visibleItems: [ClipboardItem] {
        var items = history.ordered
        if filter == .favorites { items = items.filter(\.isFavorite) }
        let query = search.trimmingCharacters(in: .whitespaces)
        if !query.isEmpty {
            items = items.filter {
                $0.text.localizedCaseInsensitiveContains(query) || ($0.sourceName?.localizedCaseInsensitiveContains(query) ?? false)
            }
        }
        return items
    }

    var selectedItem: ClipboardItem? {
        let items = visibleItems
        return items.first { $0.id == selection } ?? items.first
    }

    func moveSelection(by offset: Int) {
        let items = visibleItems
        guard !items.isEmpty else { return }
        let current = items.firstIndex { $0.id == selection } ?? 0
        selection = items[min(max(current + offset, 0), items.count - 1)].id
    }

    /// Keeps a highlight on screen after the list changes.
    func fixSelection() {
        let items = visibleItems
        if !items.contains(where: { $0.id == selection }) {
            selection = items.first?.id
        }
    }
}

/// The ⇧⌘V popup: what's been copied, newest first, pinned items on top.
/// Clicking an item pastes it where the user was typing.
struct ClipboardHistoryView: View {
    @ObservedObject var state: ClipboardPanelState
    @ObservedObject var history: ClipboardHistory
    let onChoose: (ClipboardItem, _ plainText: Bool) -> Void
    /// Pastes the item as other text: a color in another format.
    let onChooseText: (ClipboardItem, String) -> Void
    let onOpenSettings: () -> Void

    static let width: CGFloat = 380
    static let height: CGFloat = 480

    @FocusState private var searchFocused: Bool
    @State private var hovered: ClipboardItem.ID?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if history.isEnabled {
                list
            } else {
                turnedOff
            }
            Divider()
            footer
        }
        .frame(width: Self.width, height: Self.height)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12))
        )
        .onChange(of: state.focusRequest) { _ in searchFocused = true }
        .onAppear { DispatchQueue.main.async { searchFocused = true } }
        .onChange(of: state.search) { _ in state.fixSelection() }
        .onChange(of: state.filter) { _ in state.fixSelection() }
        .onReceive(history.$items) { _ in DispatchQueue.main.async { state.fixSelection() } }
    }

    // MARK: - Header

    private var header: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "line.3.horizontal")
                        .font(.app(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                    Text(localized(km: "ក្តារតម្បៀតខ្ទាស់", en: "Clipboard"))
                        .font(.app(size: 13, weight: .semibold))
                }
                .help(localized(km: "អូសដើម្បីផ្លាស់ទី", en: "Drag to move"))
                Spacer()
                Picker(localized(km: "បង្ហាញ", en: "Show"), selection: $state.filter) {
                    Text(localized(km: "ទាំងអស់", en: "All")).tag(ClipboardPanelState.Filter.all)
                    Label(localized(km: "ចូលចិត្ត", en: "Favorites"), systemImage: "star").tag(ClipboardPanelState.Filter.favorites)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()
                Button(localized(km: "សម្អាតទាំងអស់", en: "Clear All")) { history.clear() }
                    .buttonStyle(.borderless)
                    .font(.app(size: 11.5))
                    .disabled(!history.items.contains { !$0.isPinned && !$0.isFavorite })
                    .help(localized("settings.clear_history_help"))
                Button {
                    history.keepsPopupOpen.toggle()
                } label: {
                    Image(systemName: history.keepsPopupOpen ? "pin.circle.fill" : "pin.circle")
                        .font(.app(size: 15))
                        .foregroundStyle(history.keepsPopupOpen ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
                .help(history.keepsPopupOpen
                      ? localized(km: "បើកជាប់៖ បិទភ្ជាប់ធាតុជាច្រើន រួចចុច Esc ដើម្បីបិទ (⌘D)", en: "Kept open: paste several items, then press Esc to close (⌘D)")
                      : localized(km: "រក្សាទុកឱ្យបើកក្រោយបិទភ្ជាប់ ដើម្បីបិទភ្ជាប់ធាតុជាច្រើន (⌘D)", en: "Keep open after pasting, to paste several items (⌘D)"))
                .accessibilityLabel(localized(km: "រក្សាទុកឱ្យបើកក្រោយបិទភ្ជាប់", en: "Keep open after pasting"))
                .accessibilityValue(history.keepsPopupOpen ? localized(km: "បើក", en: "On") : localized("settings.shortcut.off"))
                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .font(.app(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(localized(km: "ការកំណត់ រួមទាំងផ្លូវកាត់សម្រាប់ផ្ទាំងនេះ", en: "Settings, including the shortcut for this popup"))
                .accessibilityLabel(localized("menu.settings"))
            }
            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(localized(km: "ស្វែងរក", en: "Search"), text: $state.search)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
            }
            .font(.app(size: 12.5))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(0.06)))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        // Dragging the top bar moves the popup, so a kept-open popup can be
        // moved off the text behind it.
        .background(WindowDragArea())
    }

    // MARK: - List

    @ViewBuilder
    private var list: some View {
        let items = state.visibleItems
        if items.isEmpty {
            emptyState
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            row(item, number: index < 9 ? index + 1 : nil)
                                .id(item.id)
                        }
                    }
                    .padding(10)
                }
                .onChange(of: state.selection) { id in
                    guard let id else { return }
                    withAnimation(.easeOut(duration: 0.12)) { proxy.scrollTo(id) }
                }
            }
        }
    }

    private func row(_ item: ClipboardItem, number: Int?) -> some View {
        let isSelected = item.id == (state.selectedItem?.id)
        let showsActions = isSelected || hovered == item.id
        return HStack(alignment: .top, spacing: 9) {
            preview(item)
                .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 2) {
                    iconButton(item.isPinned ? "pin.fill" : "pin", active: item.isPinned,
                               help: item.isPinned ? localized(km: "ដកការខ្ទាស់ (⌘P)", en: "Unpin (⌘P)") : localized(km: "ខ្ទាស់នៅខាងលើ (⌘P)", en: "Pin to the top (⌘P)")) {
                        history.togglePin(item)
                    }
                    .opacity(item.isPinned || showsActions ? 1 : 0)
                    iconButton(item.isFavorite ? "star.fill" : "star", active: item.isFavorite,
                               help: item.isFavorite ? localized(km: "ដកចេញពីចូលចិត្ត (⌘S)", en: "Remove from Favorites (⌘S)") : localized(km: "បន្ថែមទៅចូលចិត្ត (⌘S)", en: "Add to Favorites (⌘S)")) {
                        history.toggleFavorite(item)
                    }
                    .opacity(item.isFavorite || showsActions ? 1 : 0)
                    iconButton("trash", active: false, help: localized(km: "លុប (⌘⌫)", en: "Delete (⌘⌫)")) {
                        history.remove(item)
                    }
                    .opacity(showsActions ? 1 : 0)
                }
                if let number {
                    Text("⌘\(number)")
                        .font(.app(size: 10))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(hovered == item.id ? 0.08 : 0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor.opacity(0.6) : .clear)
        )
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { hovered = item.id } else if hovered == item.id { hovered = nil }
        }
        .onTapGesture { onChoose(item, false) }
        .contextMenu {
            Button(localized(km: "បិទភ្ជាប់", en: "Paste")) { onChoose(item, false) }
            if item.kind == .text, item.hasRichText {
                Button(localized(km: "បិទភ្ជាប់ជាអត្ថបទធម្មតា", en: "Paste as Plain Text")) { onChoose(item, true) }
            }
            if let color = history.color(for: item) {
                ForEach(ColorFormat.allCases) { format in
                    if let text = format.string(for: color) {
                        Button(localized(km: "បិទភ្ជាប់ជា \(format.title)", en: "Paste as \(format.title)")) { onChooseText(item, text) }
                    }
                }
            }
            Divider()
            Button(item.isPinned ? localized(km: "ដកការខ្ទាស់", en: "Unpin") : localized(km: "ខ្ទាស់", en: "Pin")) { history.togglePin(item) }
            Button(item.isFavorite ? localized(km: "ដកចេញពីចូលចិត្ត", en: "Remove from Favorites") : localized(km: "បន្ថែមទៅចូលចិត្ត", en: "Add to Favorites")) { history.toggleFavorite(item) }
            Divider()
            Button(localized(km: "លុប", en: "Delete")) { history.remove(item) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(localized(km: "បិទភ្ជាប់ធាតុនេះ", en: "Pastes this item"))
    }

    @ViewBuilder
    private func preview(_ item: ClipboardItem) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            switch item.kind {
                case .text:
                    if let color = history.color(for: item) {
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color(nsColor: color))
                                .frame(width: 34, height: 22)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.18))
                                }
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.text.trimmingCharacters(in: .whitespacesAndNewlines))
                                    .font(.app(size: 12.5, design: .monospaced))
                                    .lineLimit(1)
                                colorFormats(item, color: color)
                            }
                        }
                    } else {
                        Text(item.text.trimmingCharacters(in: .whitespacesAndNewlines))
                            .font(.app(size: 12.5))
                            .lineLimit(4)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                case .image:
                    if let image = history.thumbnail(for: item) {
                        Image(nsImage: image)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxWidth: 220, maxHeight: 110, alignment: .leading)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    } else {
                        Label(localized(km: "រូបភាព", en: "Image"), systemImage: "photo")
                            .font(.app(size: 12.5))
                    }
                case .files:
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(item.text.split(separator: "\n").prefix(3).enumerated()), id: \.offset) { _, name in
                            Label(String(name), systemImage: "doc")
                                .font(.app(size: 12.5))
                                .lineLimit(1)
                        }
                        if item.files.count > 3 {
                            Text(localized(km: "និង \(item.files.count - 3) ទៀត", en: "and \(item.files.count - 3) more"))
                                .font(.app(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
            }
            Text(caption(for: item))
                .font(.app(size: 10.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }

    /// HEX · RGB · UIColor: pastes the color written that way.
    private func colorFormats(_ item: ClipboardItem, color: NSColor) -> some View {
        HStack(spacing: 4) {
            ForEach(ColorFormat.allCases) { format in
                if let text = format.string(for: color) {
                    Button {
                        onChooseText(item, text)
                    } label: {
                        Text(format.title)
                            .font(.app(size: 10, weight: .medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.primary.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .help(localized(km: "បិទភ្ជាប់ \(text)", en: "Paste \(text)"))
                }
            }
        }
    }

    private static var relativeFormatters: [AppLanguage: RelativeDateTimeFormatter] = [:]

    private static func relativeFormatter(for language: AppLanguage) -> RelativeDateTimeFormatter {
        if let cached = relativeFormatters[language] { return cached }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        formatter.locale = language.locale
        relativeFormatters[language] = formatter
        return formatter
    }

    private func caption(for item: ClipboardItem) -> String {
        var parts: [String] = []
        if let source = item.sourceName { parts.append(source) }
        if item.kind == .image, let width = item.imageWidth, let height = item.imageHeight {
            parts.append("\(width) × \(height)")
        }
        let formatter = Self.relativeFormatter(for: AppLanguage.current)
        parts.append(formatter.localizedString(for: item.date, relativeTo: Date()))
        return parts.joined(separator: " · ")
    }

    private func iconButton(_ symbol: String, active: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.app(size: 11))
                .foregroundStyle(active ? Color.accentColor : Color.secondary)
                .frame(width: 20, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }

    // MARK: - Empty and off

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: state.filter == .favorites ? "star" : "doc.on.clipboard")
                .font(.app(size: 26))
                .foregroundStyle(.tertiary)
            Text(emptyMessage)
                .font(.app(size: 12.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyMessage: String {
        if !state.search.trimmingCharacters(in: .whitespaces).isEmpty {
            return localized(km: "រកមិនឃើញលទ្ធផលសម្រាប់ “\(state.search)” ទេ។", en: "Nothing matches “\(state.search)”.")
        }
        if state.filter == .favorites {
            return localized(km: "ដាក់ផ្កាយលើធាតុមួយ ដើម្បីរក្សាទុកវានៅទីនេះ។", en: "Star an item to keep it here.")
        }
        return localized(km: "ចម្លងអ្វីមួយ ហើយវានឹងបង្ហាញនៅទីនេះ។", en: "Copy something and it will show up here.")
    }

    private var turnedOff: some View {
        VStack(spacing: 10) {
            Text(localized(km: "ប្រវត្តិការចម្លងត្រូវបានបិទ។", en: "Clipboard history is off."))
                .font(.app(size: 12.5))
                .foregroundStyle(.secondary)
            Button(appTitle: localized(km: "បើក", en: "Turn On"), size: 11) { history.isEnabled = true }
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer

    @ViewBuilder
    private var footer: some View {
        if state.canPaste {
            Text(history.keepsPopupOpen
                 ? localized(km: "បើកជាប់ · អូសរបារខាងលើដើម្បីផ្លាស់ទី · esc ដើម្បីបិទ", en: "Kept open · drag the top bar to move · esc closes")
                 : localized(km: "⏎ បិទភ្ជាប់ · ⌥⏎ អត្ថបទធម្មតា · ⌘P ខ្ទាស់ · ⌘S ចូលចិត្ត · ⌘D បើកជាប់", en: "⏎ paste · ⌥⏎ plain text · ⌘P pin · ⌘S favorite · ⌘D keep open"))
                .font(.app(size: 10.5))
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
        } else {
            HStack(spacing: 6) {
                Text(SelectionReader.permissionLost
                     ? localized(km: "ធាតុត្រូវបានតែចម្លងប៉ុណ្ណោះ៖ macOS បានដកសិទ្ធិបិទភ្ជាប់ (ជាញឹកញាប់ក្រោយធ្វើបច្ចុប្បន្នភាព)។ ដកកម្មវិធីចេញពី Accessibility ដោយចុច − រួចបន្ថែមម្តងទៀត។", en: "Items are only copied: macOS dropped the paste permission (often after an update). Remove the app from Accessibility with −, then add it again.")
                     : localized(km: "ធាតុត្រូវបានចម្លង; អនុញ្ញាត Accessibility ដើម្បីបិទភ្ជាប់ដោយស្វ័យប្រវត្តិ។", en: "Items are copied; allow Accessibility to paste them for you."))
                    .font(.app(size: 10.5))
                    .foregroundStyle(SelectionReader.permissionLost ? Color.orange : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(3)
                Spacer(minLength: 4)
                Button(appTitle: SelectionReader.permissionLost ? localized("settings.permission.open") : localized("settings.permission.allow"), size: 11) {
                    SelectionReader.requestPermission()
                    SelectionReader.openPermissionSettings()
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
        }
    }
}

/// An area that drags its window: AppKit's own window drag, which works on a
/// borderless panel and even while another app is in front.
private struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
    
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ nsView: DragView, context: Context) {}
}
