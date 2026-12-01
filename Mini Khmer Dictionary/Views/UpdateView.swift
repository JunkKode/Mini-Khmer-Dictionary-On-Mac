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
            Text("Checking for Updates…")
                .font(.headline)
            ProgressView()
                .progressViewStyle(.linear)
            HStack {
                Spacer()
                Button("Cancel") { onClose() }
                    .keyboardShortcut(.cancelAction)
            }
        }
    }

    private var upToDateView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text("You're up to date!")
                    .font(.headline)
            }
            Text("Mini Khmer Dictionary \(updater.currentVersion) is currently the newest version available.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("OK") { onClose() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
    }

    private func availableView(_ release: AppRelease) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("A new version of Mini Khmer Dictionary is available!")
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)

            Text(availableSubtitle(for: release))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if !release.notes.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Release Notes")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ScrollView {
                        Text(release.notes)
                            .font(.system(size: 12))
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
                Button("Skip This Version") {
                    updater.skipVersion(release.version)
                    onClose()
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .font(.callout)

                Spacer()

                Button("Later") { onClose() }
                    .keyboardShortcut(.cancelAction)

                Button(release.downloadURL != nil ? "Download Update" : "View Release") {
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
            Text("Downloading Version \(release.version)…")
                .font(.headline)

            if total > 0 {
                ProgressView(value: Double(received), total: Double(total))
                    .progressViewStyle(.linear)
                Text("\(Self.formatBytes(received)) of \(Self.formatBytes(total))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            } else {
                ProgressView()
                    .progressViewStyle(.linear)
                Text(received > 0 ? "\(Self.formatBytes(received)) downloaded" : "Starting download…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            HStack {
                Spacer()
                Button("Cancel") { updater.cancelDownload() }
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
                Text("Ready to Install Version \(release.version)")
                    .font(.headline)
            }

            Text("The update has finished downloading. Click Install & Relaunch to install version \(release.version) automatically and restart Mini Khmer Dictionary.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button("Show in Finder") {
                    updater.revealDownloadedInstaller()
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .font(.callout)

                Spacer()

                Button("Later") { onClose() }
                    .keyboardShortcut(.cancelAction)

                Button("Install & Relaunch") {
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
            Text("Installing Version \(release.version)…")
                .font(.headline)
            ProgressView()
                .progressViewStyle(.linear)
            Text("Extracting, verifying, and relaunching Mini Khmer Dictionary…")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func failedView(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text("Update Check Failed")
                    .font(.headline)
            }

            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Spacer()
                Button("Close") { onClose() }
                    .keyboardShortcut(.cancelAction)
                Button("Try Again") {
                    updater.checkForUpdates(userInitiated: true)
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
    }

    // MARK: - Formatting

    private func availableSubtitle(for release: AppRelease) -> String {
        var text = "Version \(release.version) is available — you have \(updater.currentVersion)."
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
