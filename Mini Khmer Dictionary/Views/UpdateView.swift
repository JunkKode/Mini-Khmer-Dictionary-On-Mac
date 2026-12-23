//
//  UpdateView.swift
//  Mini Khmer Dictionary
//

import AppKit
import SwiftUI

/// Native Software Update dialog showing update availability, release notes,
/// live download progress, and the install confirmation prompt.
struct UpdateView: View {
    @ObservedObject var updater: AppUpdater
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            appIcon
            VStack(alignment: .leading, spacing: 12) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(20)
        .frame(width: 440)
        .fixedSize(horizontal: true, vertical: true)
    }

    private var appIcon: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .frame(width: 56, height: 56)
    }

    @ViewBuilder
    private var content: some View {
        switch updater.state {
            case .idle, .checking:
                checkingView
            case .upToDate:
                upToDateView
            case .available(let release):
                availableView(release)
            case .downloading(let release, let received, let total):
                downloadingView(release, received: received, total: total)
            case .readyToInstall(let release, _):
                readyToInstallView(release)
            case .installing(let release):
                installingView(release)
            case .failed(let message):
                failedView(message)
        }
    }

    // MARK: - States

    private var checkingView: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(localized(km: "កំពុងពិនិត្យមើលបច្ចុប្បន្នភាព…", en: "Checking for Updates…"))
                .font(.appHeadline)
            ProgressView()
                .progressViewStyle(.linear)
            HStack {
                Spacer()
                Button(appTitle: localized("common.cancel")) { onClose() }
                    .keyboardShortcut(.cancelAction)
            }
        }
    }

    private var upToDateView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text(localized(km: "កម្មវិធីរបស់អ្នកទាន់សម័យហើយ!", en: "You're up to date!"))
                    .font(.appHeadline)
            }
            Text(localized(km: "វចនានុក្រមខ្មែរខ្នាតតូច \(updater.currentVersion) ជាកំណែចុងក្រោយបង្អស់។", en: "Mini Khmer Dictionary \(updater.currentVersion) is currently the newest version available."))
                .font(.appCallout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(appTitle: localized("common.ok")) { onClose() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
    }

    private func availableView(_ release: AppRelease) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localized(km: "មានកំណែថ្មីនៃវចនានុក្រមខ្មែរខ្នាតតូច!", en: "A new version of Mini Khmer Dictionary is available!"))
                .font(.appHeadline)
                .fixedSize(horizontal: false, vertical: true)

            Text(availableSubtitle(for: release))
                .font(.appCallout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if !release.notes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(localized(km: "កំណត់ចំណាំកំណែថ្មី", en: "Release Notes"))
                        .font(.app(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    ScrollView {
                        Text(release.notes)
                            .font(.app(size: 12))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .padding(8)
                    }
                    .frame(height: 110)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.1))
                    )
                }
            }

            HStack(spacing: 8) {
                Button(localized(km: "រំលងកំណែនេះ", en: "Skip This Version")) {
                    updater.skipVersion(release.version)
                    onClose()
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .font(.appCallout)

                Spacer()

                Button(appTitle: localized(km: "ពេលក្រោយ", en: "Later")) { onClose() }
                    .keyboardShortcut(.cancelAction)

                Button(appTitle: release.downloadURL != nil
                       ? localized(km: "ទាញយកបច្ចុប្បន្នភាព", en: "Download Update")
                       : localized(km: "មើលកំណែថ្មី", en: "View Release")) {
                    updater.download(release)
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
            .padding(.top, 4)
        }
    }

    private func downloadingView(_ release: AppRelease, received: Int64, total: Int64) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localized(km: "កំពុងទាញយកកំណែ \(release.version)…", en: "Downloading Version \(release.version)…"))
                .font(.appHeadline)

            if total > 0 {
                ProgressView(value: Double(received), total: Double(total))
                    .progressViewStyle(.linear)
                Text(localized(km: "\(Self.formatBytes(received)) នៃ \(Self.formatBytes(total))", en: "\(Self.formatBytes(received)) of \(Self.formatBytes(total))"))
                    .font(.appCaption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            } else {
                ProgressView()
                    .progressViewStyle(.linear)
                Text(received > 0
                     ? localized(km: "បានទាញយក \(Self.formatBytes(received))", en: "\(Self.formatBytes(received)) downloaded")
                     : localized(km: "កំពុងចាប់ផ្តើមទាញយក…", en: "Starting download…"))
                    .font(.appCaption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            HStack {
                Spacer()
                Button(appTitle: localized("common.cancel")) { updater.cancelDownload() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.top, 2)
        }
    }

    private func readyToInstallView(_ release: AppRelease) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundStyle(Color.accentColor)
                Text(localized(km: "រួចរាល់ដើម្បីដំឡើងកំណែ \(release.version)", en: "Ready to Install Version \(release.version)"))
                    .font(.appHeadline)
            }

            Text(localized(km: "បានទាញយកបច្ចុប្បន្នភាពរួចរាល់។ ចុច ដំឡើង និងបើកឡើងវិញ ដើម្បីដំឡើងកំណែ \(release.version) ដោយស្វ័យប្រវត្តិ និងចាប់ផ្តើមវចនានុក្រមខ្មែរខ្នាតតូចឡើងវិញ។", en: "The update has finished downloading. Click Install & Relaunch to install version \(release.version) automatically and restart Mini Khmer Dictionary."))
                .font(.appCallout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button(localized(km: "បង្ហាញក្នុង Finder", en: "Show in Finder")) {
                    updater.revealDownloadedInstaller()
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .font(.appCallout)

                Spacer()

                Button(appTitle: localized(km: "ពេលក្រោយ", en: "Later")) { onClose() }
                    .keyboardShortcut(.cancelAction)

                Button(appTitle: localized(km: "ដំឡើង និងបើកឡើងវិញ", en: "Install & Relaunch")) {
                    updater.installUpdate()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
            .padding(.top, 4)
        }
    }

    private func installingView(_ release: AppRelease) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localized(km: "កំពុងដំឡើងកំណែ \(release.version)…", en: "Installing Version \(release.version)…"))
                .font(.appHeadline)
            ProgressView()
                .progressViewStyle(.linear)
            Text(localized(km: "កំពុងស្រង់ឯកសារ ផ្ទៀងផ្ទាត់ និងបើកវចនានុក្រមខ្មែរខ្នាតតូចឡើងវិញ…", en: "Extracting, verifying, and relaunching Mini Khmer Dictionary…"))
                .font(.appCallout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func failedView(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(localized(km: "ការពិនិត្យបច្ចុប្បន្នភាពបរាជ័យ", en: "Update Check Failed"))
                    .font(.appHeadline)
            }

            Text(message)
                .font(.appCallout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Spacer()
                Button(appTitle: localized(km: "បិទ", en: "Close")) { onClose() }
                    .keyboardShortcut(.cancelAction)
                Button(appTitle: localized(km: "ព្យាយាមម្តងទៀត", en: "Try Again")) {
                    updater.checkForUpdates(userInitiated: true)
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
    }

    // MARK: - Formatting

    private func availableSubtitle(for release: AppRelease) -> String {
        var text = localized(
            km: "មានកំណែ \(release.version) — អ្នកកំពុងប្រើកំណែ \(updater.currentVersion)។",
            en: "Version \(release.version) is available — you have \(updater.currentVersion)."
        )
        if let size = release.assetSize, size > 0 {
            text += " (\(Self.formatBytes(size)))"
        }
        return text
    }

    private static let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter
    }()

    private static func formatBytes(_ bytes: Int64) -> String {
        byteFormatter.string(fromByteCount: bytes)
    }
}
