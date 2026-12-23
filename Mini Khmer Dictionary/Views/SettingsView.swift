//
//  SettingsView.swift
//  Mini Khmer Dictionary
//

import AppKit
import SwiftUI

/// Shortcuts, clipboard history, and update options.
struct SettingsView: View {
    @ObservedObject var hotkeys: HotkeySettings
    @ObservedObject var history: ClipboardHistory
    @ObservedObject var updater: AppUpdater
    @ObservedObject private var localization = LocalizationManager.shared
    let onCheckForUpdates: () -> Void
    @AppStorage(ColorFormat.storageKey) private var colorFormat: ColorFormat = .hex
    @AppStorage(WeekStart.storageKey) private var weekStart: WeekStart = .monday

    var body: some View {
        Form {
            Section {
                Picker(localized("language.title"), selection: Binding(
                    get: { localization.language },
                    set: { AppLanguage.choose($0) }
                )) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text(localized("language.section"))
            } footer: {
                Text(localized("language.default_note"))
                    .font(.appCaption)
                    .foregroundStyle(.secondary)
            }

            Section {
                ForEach(HotkeyAction.allCases) { action in
                    LabeledContent(action.title) {
                        HotkeyRecorder(action: action, settings: hotkeys)
                    }
                }
            } header: {
                Text(localized("settings.shortcuts"))
            } footer: {
                Text(localized("settings.shortcuts_footer"))
                    .font(.appCaption)
                    .foregroundStyle(.secondary)
            }

            Section(localized("settings.clipboard_history")) {
                Toggle(localized("settings.keep_history"), isOn: $history.isEnabled)
                LabeledContent(localized(km: "រក្សាទុកច្រើនបំផុត", en: "Keep up to")) {
                    HStack(spacing: 6) {
                        TextField("", value: $history.limit, format: .number)
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 64)
                        Stepper("", value: $history.limit, in: ClipboardHistory.limitRange, step: 10)
                            .labelsHidden()
                        Text(localized(km: "ធាតុ", en: "items"))
                            .foregroundStyle(.secondary)
                    }
                }
                .help(localized(
                    km: "ធាតុចាស់ជាងនេះត្រូវលុបដោយស្វ័យប្រវត្តិ ដើម្បីសន្សំទំហំ។ ធាតុដែលបានខ្ទាស់ និងចូលចិត្ត មិនត្រូវលុបទេ។",
                    en: "Older items are deleted automatically to save space. Pinned and favorite items are never deleted."
                ))
                LabeledContent(localized("settings.saved_items")) {
                    HStack {
                        Text("\(history.items.count)")
                            .foregroundStyle(.secondary)
                        Button(appTitle: localized("settings.clear_history")) { history.clear() }
                            .disabled(!history.items.contains { !$0.isPinned && !$0.isFavorite })
                            .help(localized("settings.clear_history_help"))
                    }
                }
            }

            Section(localized(km: "ប្រតិទិន", en: "Calendar")) {
                Picker(localized(km: "សប្ដាហ៍ចាប់ផ្ដើមថ្ងៃ", en: "Week starts on"), selection: Binding(
                    get: { weekStart },
                    set: { WeekStart.choose($0) }
                )) {
                    ForEach(WeekStart.allCases) { start in
                        Text(start.title).tag(start)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section {
                Picker(localized(km: "ចម្លងពណ៌ជា", en: "Copy colors as"), selection: $colorFormat) {
                    ForEach(ColorFormat.allCases) { format in
                        Text(format.title).tag(format)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text(localized(km: "ឧបករណ៍ចាប់ពណ៌", en: "Color Picker"))
            } footer: {
                Text(localized(
                    km: "ពណ៌នីមួយៗក្នុងប្រវត្តិការចម្លង អាចបិទភ្ជាប់ជា HEX, RGB ឬ UIColor បាន។",
                    en: "Any color in the clipboard history can also be pasted as HEX, RGB or UIColor."
                ))
                .font(.appCaption)
                .foregroundStyle(.secondary)
            }

            Section(localized("settings.updates")) {
                Toggle(localized("settings.auto_check_updates"), isOn: $updater.automaticallyChecks)
                LabeledContent(localized("settings.version_format", updater.currentVersion)) {
                    Button(appTitle: updateButtonTitle) {
                        onCheckForUpdates()
                    }
                }
            }

            if !SelectionReader.hasPermission {
                Section(localized("settings.permission")) {
                    LabeledContent {
                        Button(appTitle: SelectionReader.permissionLost ? localized("settings.permission.open") : localized("settings.permission.allow")) {
                            SelectionReader.requestPermission()
                            SelectionReader.openPermissionSettings()
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(localized("settings.permission.message"))
                            Text(SelectionReader.permissionAdvice)
                                .font(.appCaption)
                                .foregroundStyle(SelectionReader.permissionLost ? Color.orange : Color.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var updateButtonTitle: String {
        switch updater.state {
            case .readyToInstall(let release, _):
                return localized("settings.update.install_format", release.version)
            case .available(let release):
                return localized("settings.update.update_format", release.version)
            case .installing:
                return localized("settings.update.installing")
            case .downloading:
                return localized("settings.update.downloading")
            case .checking:
                return localized("settings.update.checking")
            case .idle, .upToDate, .failed:
                return localized("settings.update.check")
        }
    }
}

/// A button that shows a shortcut and, once clicked, records the next key
/// combination typed.
struct HotkeyRecorder: View {
    let action: HotkeyAction
    @ObservedObject var settings: HotkeySettings
    @Environment(\.appLanguage) private var appLanguage

    @State private var isRecording = false
    @State private var error: String?
    @State private var monitor: Any?

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 6) {
                Button {
                    isRecording ? stop() : start()
                } label: {
                    Text(label)
                        .font(.app(size: 12.5, weight: isRecording ? .regular : .medium))
                        .foregroundStyle(isRecording || settings.hotkey(for: action) == nil ? .secondary : .primary)
                        .frame(minWidth: 110)
                }
                .help(isRecording ? localized("settings.shortcut.recording_help") : localized("settings.shortcut.click_help"))

                Menu {
                    Button(localized("settings.shortcut.turn_off")) {
                        stop()
                        settings.change(action, to: nil)
                    }
                    .disabled(settings.hotkey(for: action) == nil)
                    Button(localized("settings.shortcut.reset_format", action.defaultHotkey.display)) {
                        stop()
                        error = settings.change(action, to: action.defaultHotkey)?.message
                    }
                    .disabled(settings.hotkey(for: action) == action.defaultHotkey)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .accessibilityLabel(localized("settings.shortcut.more_options_format", action.title))
            }
            if let error {
                Text(error)
                    .font(.appCaption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onDisappear { stop() }
        .onReceive(NotificationCenter.default.publisher(for: SettingsWindowController.willClose)) { _ in stop() }
    }

    private var label: String {
        if isRecording { return localized("settings.shortcut.type") }
        return settings.display(for: action) ?? localized("settings.shortcut.off")
    }

    private func start() {
        error = nil
        isRecording = true
        settings.suspend()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Only keys typed in Settings; other windows keep theirs.
            guard event.window?.identifier == SettingsWindowController.identifier else { return event }
            MainActor.assumeIsolated { record(event) }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard isRecording else { return }
        isRecording = false
        settings.resume()
    }

    private func record(_ event: NSEvent) {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if event.keyCode == 53, flags.isEmpty {  // escape cancels
            stop()
            return
        }
        switch Hotkey.from(event) {
            case .failure(let problem):
                error = problem.message
            case .success(let hotkey):
                if !settings.isAvailable(hotkey) {
                    error = HotkeyError.taken(hotkey.display).message
                    return
                }
                stop()
                error = settings.change(action, to: hotkey)?.message
        }
    }
}
