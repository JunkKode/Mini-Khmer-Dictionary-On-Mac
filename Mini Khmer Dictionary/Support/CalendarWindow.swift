//
//  CalendarWindow.swift
//  Mini Khmer Dictionary
//

import AppKit
import SwiftUI

/// Standalone resizable Khmer Calendar window opened when clicking the
/// desktop/Notification Center Khmer Calendar widget.
@MainActor
final class CalendarWindowController: NSObject, NSWindowDelegate {
    private let calendar: CalendarModel
    private let calculator: CalculatorModel
    private var window: NSWindow?
    private var keyMonitor: Any?

    init(calendar: CalendarModel, calculator: CalculatorModel) {
        self.calendar = calendar
        self.calculator = calculator
        super.init()
        NotificationCenter.default.addObserver(forName: AppTheme.didChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.window?.appearance = AppTheme.current.appearance
            }
        }
    }

    func show(selecting day: CalendarDay? = nil) {
        if let day {
            calendar.select(day)
        } else {
            calendar.goToToday()
        }
        let window = self.window ?? makeWindow()
        self.window = window
        window.appearance = AppTheme.current.appearance
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        startKeyMonitor()
    }

    private func makeWindow() -> NSWindow {
        let hosting = NSHostingController(
            rootView: FullCalendarWindowView(calendar: calendar, calculator: calculator)
        )
        let window = NSWindow(contentViewController: hosting)
        window.title = "Khmer Calendar"
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.collectionBehavior.insert(.fullScreenPrimary)
        window.setContentSize(NSSize(width: 820, height: 580))
        window.contentMinSize = NSSize(width: 660, height: 500)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }

    func windowWillClose(_ notification: Notification) {
        stopKeyMonitor()
    }

    private func startKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let consumed = MainActor.assumeIsolated { () -> Bool in
                guard let self, let window = self.window, event.window === window else { return false }
                if event.keyCode == 53 {  // escape closes the window
                    window.close()
                    return true
                }
                return self.calendar.handleKeyDown(event)
            }
            return consumed ? nil : event
        }
    }

    private func stopKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
        keyMonitor = nil
    }
}

private struct FullCalendarWindowView: View {
    @ObservedObject var calendar: CalendarModel
    @ObservedObject var calculator: CalculatorModel

    var body: some View {
        CalendarView(model: calendar, onCopy: calculator.copy, isStandalone: true)
            .background(Color(nsColor: .windowBackgroundColor))
            .overlay(alignment: .bottom) {
                if let copied = calculator.copiedText {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        Text("Copied").foregroundStyle(.secondary)
                        Text(copied).fontWeight(.medium).lineLimit(1)
                    }
                    .font(.system(size: 12))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(.regularMaterial, in: Capsule())
                    .overlay { Capsule().strokeBorder(Color.primary.opacity(0.08)) }
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 2)
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .animation(.easeOut(duration: 0.18), value: calculator.copiedText)
                    .accessibilityHidden(true)
                }
            }
    }
}
