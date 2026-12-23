//
//  PopoverRootView.swift
//  Mini Khmer Dictionary
//

import SwiftUI

/// Switches the popover between looking words up, checking text and
/// calculating.
struct PopoverRootView: View {
    let dictionary: DictionaryModel
    @ObservedObject private var navigation = PopoverNavigation.shared
    let checker: SpellCheckModel
    let calculator: CalculatorModel
    let calendar: CalendarModel
    @ObservedObject private var localization = LocalizationManager.shared
    @AppStorage(AppTheme.storageKey) private var themeName = AppTheme.system.rawValue
    /// Tabs are mounted on first visit and kept alive so switching back is instant.
    @State private var mountedModes: Set<PopoverMode> = []
    
    static let size = CGSize(width: 620, height: 540)
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Spacer(minLength: 0)
                ViewThatFits(in: .horizontal) {
                    PopoverTabBar(selection: $navigation.mode, labels: .full)
                    PopoverTabBar(selection: $navigation.mode, labels: .short)
                    PopoverTabBar(selection: $navigation.mode, labels: .icons)
                }
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    languageMenu
                    themeMenu
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .help(localized("popover.tabs_help"))
            
            Divider()
            
            ZStack {
                ForEach(PopoverMode.allCases, id: \.self) { mode in
                    if mountedModes.contains(mode) || mode == navigation.mode {
                        let isActive = mode == navigation.mode
                        // Equatable on its mode only: switching tabs changes
                        // the modifiers below, never the pages themselves, so
                        // SwiftUI doesn't rebuild every page kept alive.
                        TabPage(mode: mode, dictionary: dictionary, checker: checker, calculator: calculator, calendar: calendar)
                            .equatable()
                            .environment(\.isActiveTab, isActive)
                            .opacity(isActive ? 1 : 0)
                            .allowsHitTesting(isActive)
                            .accessibilityHidden(!isActive)
                            .zIndex(isActive ? 1 : 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            mountedModes.insert(navigation.mode)
        }
        .onChange(of: navigation.mode) { newMode in
            mountedModes.insert(newMode)
            // Keep hidden editors from swallowing keystrokes on the newly active tab.
            if let window = NSApp.keyWindow, window.firstResponder is NSText {
                window.makeFirstResponder(nil)
            }
            switch newMode {
                case .lookUp: dictionary.requestSearchFocus()
                case .check: checker.requestFocus()
                case .calculate: calculator.requestFocus()
                case .calendar, .currency, .number, .units, .loan, .date: break
            }
        }
    }

    private var languageMenu: some View {
        Menu {
            Picker(localized("menu.language"), selection: Binding(
                get: { localization.language },
                set: { AppLanguage.choose($0) }
            )) {
                ForEach(AppLanguage.allCases) { language in
                    Text(language.displayName).tag(language)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Text(localization.language == .khmer ? "ខ្មែរ" : "EN")
                .font(.app(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("\(localized(km: "ភាសា៖", en: "Language:")) \(localization.language.nativeName)")
        .accessibilityLabel(localized("menu.language"))
    }

    private var themeMenu: some View {
        Menu {
            Picker(localized("menu.appearance"), selection: Binding(
                get: { AppTheme(rawValue: themeName) ?? .system },
                set: { AppTheme.choose($0); themeName = $0.rawValue }
            )) {
                ForEach(AppTheme.allCases) { theme in
                    Label(theme.title, systemImage: theme.icon).tag(theme)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: (AppTheme(rawValue: themeName) ?? .system).icon)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(localized("popover.appearance_help_format", (AppTheme(rawValue: themeName) ?? .system).title))
        .accessibilityLabel(localized("menu.appearance"))
    }
    
}

/// One page of the popover. Compared by mode alone (the models are the same
/// objects for the life of the app), so a tab switch doesn't re-run it.
private struct TabPage: View, Equatable {
    let mode: PopoverMode
    let dictionary: DictionaryModel
    let checker: SpellCheckModel
    let calculator: CalculatorModel
    let calendar: CalendarModel

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool { lhs.mode == rhs.mode }

    var body: some View {
        switch mode {
            case .lookUp:
                DictionaryPopoverView(model: dictionary)
            case .check:
                SpellCheckView(model: checker, onLookUp: dictionary.lookUp)
            case .calculate:
                CalculatorView(model: calculator)
            case .calendar:
                CalendarView(model: calendar, onCopy: calculator.copy)
                    .overlay(alignment: .bottom) { CopyToastOverlay(calculator: calculator) }
            case .currency, .number, .units, .loan, .date:
                if let tool = mode.tool {
                    ToolsView(tool: tool, onCopy: calculator.copy)
                        .overlay(alignment: .bottom) { CopyToastOverlay(calculator: calculator) }
                }
        }
    }
}

/// Whether the page is the one showing. Hidden pages stay mounted; anything
/// animating on its own reads this to stop while out of sight.
extension EnvironmentValues {
    var isActiveTab: Bool {
        get { self[IsActiveTabKey.self] }
        set { self[IsActiveTabKey.self] = newValue }
    }
}

private struct IsActiveTabKey: EnvironmentKey {
    static let defaultValue = true
}

private struct CopyToastOverlay: View {
    @ObservedObject var calculator: CalculatorModel

    var body: some View {
        if let copied = calculator.copiedText {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text(localized("common.copied")).foregroundStyle(.secondary)
                Text(copied).fontWeight(.medium).lineLimit(1)
            }
            .font(.app(size: 12))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.regularMaterial, in: Capsule())
            .overlay { Capsule().strokeBorder(Color.primary.opacity(0.08)) }
            .shadow(color: .black.opacity(0.18), radius: 8, y: 2)
            .padding(.bottom, 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .animation(.easeOut(duration: 0.18), value: calculator.copiedText)
            .accessibilityHidden(true)
        }
    }
}

/// The popover's tabs. Drawn in SwiftUI rather than with a segmented
/// control: the control, nested in the popover, could keep showing an old
/// tab as selected. Here the highlight is read straight from `selection`, and
/// slides to the tab picked.
struct PopoverTabBar: View {
    @Binding var selection: PopoverMode
    let labels: Labels
    
    enum Labels { case full, short, icons }
    
    @Namespace private var highlight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appLanguage) private var appLanguage
    
    var body: some View {
        HStack(spacing: 2) {
            ForEach(PopoverMode.allCases, id: \.self) { mode in
                tab(mode)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.07)))
        .fixedSize()
        // Animate only the sliding pill inside the tab bar, not the tab content swap.
        .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.85), value: selection)
    }
    
    private func tab(_ mode: PopoverMode) -> some View {
        let isSelected = mode == selection
        return Button {
            selection = mode
        } label: {
            Group {
                switch labels {
                    case .full: Text(mode.title)
                    case .short: Text(mode.shortTitle)
                    case .icons: Image(systemName: mode.icon)
                }
            }
            .font(.app(size: 12, weight: isSelected ? .semibold : .regular))
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .padding(.horizontal, labels == .icons ? 9 : 8)
            .padding(.vertical, 4)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.accentColor)
                        .matchedGeometryEffect(id: "selected", in: highlight)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(mode.title)
        .accessibilityLabel(mode.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
