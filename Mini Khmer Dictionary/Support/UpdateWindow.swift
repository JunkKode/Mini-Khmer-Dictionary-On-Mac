//
//  UpdateWindow.swift
//  Mini Khmer Dictionary
//

import AppKit
import SwiftUI

/// Hosts `UpdateView` in a standalone window so update prompts, download
/// progress, and install confirmations appear cleanly above other apps.
@MainActor
final class UpdateWindowController: NSObject, NSWindowDelegate {
    private let updater: AppUpdater
    private var window: NSWindow?

    init(updater: AppUpdater = .shared) {
        self.updater = updater
        super.init()
    }

    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        window.appearance = AppTheme.current.appearance
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }

    private func makeWindow() -> NSWindow {
        let hosting = NSHostingController(
            rootView: UpdateView(updater: updater) { [weak self] in
                self?.close()
            }
        )
        let window = NSWindow(contentViewController: hosting)
        window.title = "Software Update"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }
}
