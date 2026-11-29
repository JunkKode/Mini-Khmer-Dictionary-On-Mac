//
//  AppUpdater.swift
//  Mini Khmer Dictionary
//

import AppKit
import Combine
import Foundation

/// A GitHub Release that can be downloaded and installed.
nonisolated struct AppRelease: Equatable, Sendable {
    let version: String
    let tagName: String
    let title: String
    let notes: String
    let releasePageURL: URL
    let downloadURL: URL?
    let assetName: String?
    let assetSize: Int64?
}

/// Dotted semantic version comparison (`1.10.0 > 1.2.0`, `1.0 == 1.0.0`).
nonisolated struct AppVersion: Comparable, Sendable {
    let core: [Int]
    let isPrerelease: Bool

    init(_ raw: String) {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("v") || cleaned.hasPrefix("V") {
            cleaned.removeFirst()
        }
        let withoutBuild = cleaned.split(separator: "+", maxSplits: 1).first.map(String.init) ?? cleaned
        let parts = withoutBuild.split(separator: "-", maxSplits: 1)
        let numeric = parts.first.map(String.init) ?? withoutBuild
        self.core = numeric.split(separator: ".").map { Int($0) ?? 0 }
        self.isPrerelease = parts.count > 1
    }

    static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        let count = max(lhs.core.count, rhs.core.count)
        for index in 0..<count {
            let left = index < lhs.core.count ? lhs.core[index] : 0
            let right = index < rhs.core.count ? rhs.core[index] : 0
            if left != right { return left < right }
        }
        // A pre-release (e.g. 1.2.0-beta.1) sorts before the final release (1.2.0).
        if lhs.isPrerelease != rhs.isPrerelease {
            return lhs.isPrerelease && !rhs.isPrerelease
        }
        return false
    }
}

/// Checks GitHub Releases for newer versions, downloads the `.dmg` with live
/// progress, and opens the installer when the user confirms.
@MainActor
final class AppUpdater: ObservableObject {
    static let shared = AppUpdater()

    enum State: Equatable {
        case idle
        case checking
        case upToDate(latestVersion: String)
        case available(AppRelease)
        case downloading(AppRelease, receivedBytes: Int64, totalBytes: Int64)
        case readyToInstall(AppRelease, fileURL: URL)
        case failed(String)
    }

    private static let repoOwner = "JunkKode"
    private static let repoName = "Mini-Khmer-Dictionary-On-Mac"
    private static let autoCheckKey = "automaticallyChecksForUpdates"
    private static let lastCheckKey = "lastUpdateCheckDate"
    private static let skippedVersionKey = "skippedUpdateVersion"
    private static let autoCheckInterval: TimeInterval = 60 * 60 * 24  // 24 hours

    @Published private(set) var state: State = .idle
    @Published var automaticallyChecks: Bool = UserDefaults.standard.object(forKey: AppUpdater.autoCheckKey) as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(automaticallyChecks, forKey: Self.autoCheckKey)
        }
    }

    /// Called when an automatic check finds a new version or a download
    /// finishes, so the app can bring the Software Update window to the front.
    var onNeedsPresentation: (() -> Void)?

    private var checkTask: Task<Void, Never>?
    private var downloadSession: URLSession?
    private var downloadTask: URLSessionDownloadTask?
    private var activeDownloadRelease: AppRelease?

    private init() {}

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var currentBuild: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
    }

    /// The latest release if one is currently available, downloading, or ready.
    var availableRelease: AppRelease? {
        switch state {
            case .available(let release),
                 .downloading(let release, _, _),
                 .readyToInstall(let release, _):
                return release
            case .idle, .checking, .upToDate, .failed:
                return nil
        }
    }

    private var updatesDirectory: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return caches.appendingPathComponent("Updates", isDirectory: true)
    }

    // MARK: - Checking

    /// Schedules a quiet background check shortly after launch if enabled and
    /// due. Pops up the update dialog only when a non-skipped update is found.
    func startAutomaticChecks(onNeedsPresentation: @escaping () -> Void) {
        self.onNeedsPresentation = onNeedsPresentation
        guard automaticallyChecks else { return }
        if let lastCheck = UserDefaults.standard.object(forKey: Self.lastCheckKey) as? Date,
           Date().timeIntervalSince(lastCheck) < Self.autoCheckInterval {
            return
        }
        Task {
            try? await Task.sleep(for: .seconds(4))
            guard self.automaticallyChecks else { return }
            self.checkForUpdates(userInitiated: false)
        }
    }

    /// Checks GitHub Releases for a newer version.
    ///
    /// When `userInitiated` is `true`, the dialog opens right away and reports
    /// up-to-date or error states. If a download is already in progress or
    /// finished, it keeps that state instead of restarting.
    func checkForUpdates(userInitiated: Bool) {
        if case .downloading = state {
            if userInitiated { onNeedsPresentation?() }
            return
        }
        if case .readyToInstall(_, let url) = state, FileManager.default.fileExists(atPath: url.path) {
            if userInitiated { onNeedsPresentation?() }
            return
        }

        if userInitiated {
            onNeedsPresentation?()
        }
        guard state != .checking else { return }

        state = .checking
        checkTask?.cancel()
        checkTask = Task { [weak self] in
            guard let self else { return }
            do {
                let release = try await Self.fetchLatestRelease(currentVersion: self.currentVersion)
                guard !Task.isCancelled else { return }
                UserDefaults.standard.set(Date(), forKey: Self.lastCheckKey)

                if AppVersion(release.version) > AppVersion(self.currentVersion) {
                    let skipped = UserDefaults.standard.string(forKey: Self.skippedVersionKey)
                    if !userInitiated && skipped == release.version {
                        self.state = .idle
                        return
                    }
                    // If this exact installer was already downloaded earlier,
                    // jump straight to the install prompt.
                    if let existing = self.existingDownload(for: release) {
                        self.state = .readyToInstall(release, fileURL: existing)
                    } else {
                        self.state = .available(release)
                    }
                    self.onNeedsPresentation?()
                } else {
                    self.state = userInitiated ? .upToDate(latestVersion: release.version) : .idle
                }
            } catch {
                guard !Task.isCancelled else { return }
                if userInitiated {
                    self.state = .failed(Self.userMessage(for: error))
                } else {
                    self.state = .idle
                }
            }
        }
    }

    // MARK: - Downloading

    func download(_ release: AppRelease) {
        guard let url = release.downloadURL else {
            NSWorkspace.shared.open(release.releasePageURL)
            return
        }
        UserDefaults.standard.removeObject(forKey: Self.skippedVersionKey)
        cancelDownloadTaskOnly()

        let fileName = release.assetName ?? "Mini-Khmer-Dictionary-\(release.version).dmg"
        let destination = updatesDirectory.appendingPathComponent(fileName)
        activeDownloadRelease = release
        state = .downloading(release, receivedBytes: 0, totalBytes: release.assetSize ?? -1)

        let delegate = DownloadDelegate(
            destination: destination,
            updatesDirectory: updatesDirectory,
            onProgress: { [weak self] received, total in
                Task { @MainActor [weak self] in
                    guard let self, let active = self.activeDownloadRelease, active == release else { return }
                    let expected = total > 0 ? total : (release.assetSize ?? -1)
                    self.state = .downloading(release, receivedBytes: received, totalBytes: expected)
                }
            },
            onFinished: { [weak self] result in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.downloadTask = nil
                    self.downloadSession?.finishTasksAndInvalidate()
                    self.downloadSession = nil
                    self.activeDownloadRelease = nil
                    switch result {
                        case .success(let fileURL):
                            self.state = .readyToInstall(release, fileURL: fileURL)
                            self.onNeedsPresentation?()
                        case .failure(let error):
                            if (error as NSError).code == NSURLErrorCancelled {
                                self.state = .available(release)
                            } else {
                                self.state = .failed("Download failed: \(error.localizedDescription)")
                            }
                    }
                }
            }
        )

        var request = URLRequest(url: url)
        request.setValue("Mini-Khmer-Dictionary/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
        let task = session.downloadTask(with: request)
        downloadSession = session
        downloadTask = task
        task.resume()
    }

    func cancelDownload() {
        let release = activeDownloadRelease
        cancelDownloadTaskOnly()
        if let release {
            state = .available(release)
        } else {
            state = .idle
        }
    }

    private func cancelDownloadTaskOnly() {
        downloadTask?.cancel()
        downloadTask = nil
        downloadSession?.invalidateAndCancel()
        downloadSession = nil
        activeDownloadRelease = nil
    }

    // MARK: - Installing and Skipping

    /// Opens the downloaded `.dmg` installer via macOS DiskImageMounter and
    /// quits the running app so dragging the new bundle to Applications
    /// replaces it cleanly.
    func installUpdate() {
        guard case .readyToInstall(_, let fileURL) = state else { return }
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            state = .failed("The downloaded installer could not be found. Please download it again.")
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.open(fileURL, configuration: configuration) { [weak self] _, error in
            Task { @MainActor [weak self] in
                if let error {
                    self?.state = .failed("Could not open the installer: \(error.localizedDescription)")
                    return
                }
                // Give Finder/DiskImageMounter a moment to receive the open event
                // before quitting this instance.
                try? await Task.sleep(for: .milliseconds(450))
                NSApp.terminate(nil)
            }
        }
    }

    func revealDownloadedInstaller() {
        guard case .readyToInstall(_, let fileURL) = state else { return }
        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
    }

    func skipVersion(_ version: String) {
        UserDefaults.standard.set(version, forKey: Self.skippedVersionKey)
        state = .idle
    }

    private func existingDownload(for release: AppRelease) -> URL? {
        guard let name = release.assetName else { return nil }
        let url = updatesDirectory.appendingPathComponent(name)
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? Int64, size > 0 else {
            return nil
        }
        if let expected = release.assetSize, expected > 0, size != expected {
            return nil
        }
        return url
    }

    // MARK: - GitHub API

    private static func fetchLatestRelease(currentVersion: String) async throws -> AppRelease {
        let url = URL(string: "https://api.github.com/repos/\(repoOwner)/\(repoName)/releases/latest")!
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Mini-Khmer-Dictionary/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw UpdateError.invalidResponse
        }
        switch http.statusCode {
            case 200...299:
                break
            case 404:
                throw UpdateError.noReleases
            case 403:
                throw UpdateError.rateLimited
            default:
                throw UpdateError.httpStatus(http.statusCode)
        }

        let payload = try JSONDecoder().decode(GitHubRelease.self, from: data)
        let version = payload.tagName.hasPrefix("v") || payload.tagName.hasPrefix("V")
            ? String(payload.tagName.dropFirst())
            : payload.tagName
        guard let pageURL = URL(string: payload.htmlURL) else {
            throw UpdateError.invalidResponse
        }

        let preferredAsset = payload.assets.first { $0.name.lowercased().hasSuffix(".dmg") }
            ?? payload.assets.first { $0.name.lowercased().hasSuffix(".zip") }
        let downloadURL = preferredAsset.flatMap { URL(string: $0.browserDownloadURL) }
        let title = payload.name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let notes = payload.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        return AppRelease(
            version: version,
            tagName: payload.tagName,
            title: (title?.isEmpty == false ? title! : "Mini Khmer Dictionary \(version)"),
            notes: notes,
            releasePageURL: pageURL,
            downloadURL: downloadURL,
            assetName: preferredAsset?.name,
            assetSize: preferredAsset?.size
        )
    }

    private static func userMessage(for error: Error) -> String {
        if let updateError = error as? UpdateError {
            return updateError.message
        }
        if let urlError = error as? URLError {
            switch urlError.code {
                case .notConnectedToInternet, .networkConnectionLost:
                    return "No internet connection. Please connect to the internet and try again."
                case .timedOut:
                    return "The request timed out. Please try again."
                default:
                    return urlError.localizedDescription
            }
        }
        return error.localizedDescription
    }
}

// MARK: - DTOs & Download Delegate

private nonisolated struct GitHubRelease: Decodable, Sendable {
    let tagName: String
    let name: String?
    let body: String?
    let htmlURL: String
    let assets: [GitHubAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case assets
    }
}

private nonisolated struct GitHubAsset: Decodable, Sendable {
    let name: String
    let browserDownloadURL: String
    let size: Int64

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
        case size
    }
}

private nonisolated enum UpdateError: Error, Sendable {
    case invalidResponse
    case noReleases
    case rateLimited
    case httpStatus(Int)

    var message: String {
        switch self {
            case .invalidResponse:
                return "Received an unexpected response from GitHub."
            case .noReleases:
                return "No published releases were found yet."
            case .rateLimited:
                return "GitHub API rate limit reached. Please try again later."
            case .httpStatus(let code):
                return "Server returned status code \(code)."
        }
    }
}

private nonisolated final class DownloadDelegate: NSObject, URLSessionDownloadDelegate, Sendable {
    let destination: URL
    let updatesDirectory: URL
    let onProgress: @Sendable (Int64, Int64) -> Void
    let onFinished: @Sendable (Result<URL, Error>) -> Void

    init(
        destination: URL,
        updatesDirectory: URL,
        onProgress: @escaping @Sendable (Int64, Int64) -> Void,
        onFinished: @escaping @Sendable (Result<URL, Error>) -> Void
    ) {
        self.destination = destination
        self.updatesDirectory = updatesDirectory
        self.onProgress = onProgress
        self.onFinished = onFinished
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        onProgress(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            onFinished(.failure(UpdateError.httpStatus(http.statusCode)))
            return
        }
        do {
            let fm = FileManager.default
            try fm.createDirectory(at: updatesDirectory, withIntermediateDirectories: true)
            // Remove older downloaded installers to keep caches tidy.
            if let existing = try? fm.contentsOfDirectory(at: updatesDirectory, includingPropertiesForKeys: nil) {
                for file in existing {
                    try? fm.removeItem(at: file)
                }
            }
            try fm.moveItem(at: location, to: destination)
            onFinished(.success(destination))
        } catch {
            onFinished(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            onFinished(.failure(error))
        }
    }
}
