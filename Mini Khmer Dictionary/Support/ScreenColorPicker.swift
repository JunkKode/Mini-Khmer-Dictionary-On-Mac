//
//  ScreenColorPicker.swift
//  Mini Khmer Dictionary
//

import AppKit
import Combine
import ScreenCaptureKit
import SwiftUI

/// ⇧⌘C: picks a color anywhere on screen. The color is copied as a hex code
/// (`#1E90FF`), lands in the clipboard history with a swatch, and a small
/// badge beside the pointer confirms it.
///
/// With the Screen Recording permission, the app's own magnifier follows the
/// pointer and shows the code under it while hovering (`LiveColorPicker`).
/// Without it, macOS's own magnifier (`NSColorSampler`) is used: it needs no
/// permission but can't show the code until the click. Escape cancels either.
@MainActor
enum ScreenColorPicker {
    private static var sampler: NSColorSampler?
    private static var badge: NSPanel?
    private static var hideTask: Task<Void, Never>?
    private static let askedKey = "colorPickerAskedForScreenRecording"

    static var isPicking: Bool {
        if sampler != nil { return true }
        if #available(macOS 14.0, *) { return LiveColorPicker.shared.isActive }
        return false
    }

    static func pick() {
        guard !isPicking else { return }
        if #available(macOS 14.0, *) {
            if CGPreflightScreenCaptureAccess() {
                LiveColorPicker.shared.start { color in
                    picked(color)
                }
                return
            }
            // The first time only: macOS asks for the permission (and needs
            // the app reopened after it's given). Until then, and if it's
            // refused, the system magnifier below does the job.
            if !UserDefaults.standard.bool(forKey: askedKey) {
                UserDefaults.standard.set(true, forKey: askedKey)
                CGRequestScreenCaptureAccess()
                return
            }
        }
        pickWithSystemSampler()
    }

    private static func picked(_ color: NSColor) {
        guard let text = ColorFormat.preferred.string(for: color) else { return }
        copy(text)
        showBadge(hex: text, color: color)
    }

    private static func pickWithSystemSampler() {
        let sampler = NSColorSampler()
        self.sampler = sampler
        sampler.show { color in
            MainActor.assumeIsolated {
                ScreenColorPicker.sampler = nil
                if let color { picked(color) }
            }
        }
    }

    private static func copy(_ hex: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(hex, forType: .string)
        ClipboardHistory.shared.captureNow(
            sourceName: localized(km: "ឧបករណ៍ចាប់ពណ៌", en: "Color Picker"),
            sourceBundleID: Bundle.main.bundleIdentifier
        )
        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [.announcement: localized(km: "បានចម្លង \(hex)", en: "Copied \(hex)")]
        )
    }

    // MARK: - Badge

    private static func showBadge(hex: String, color: NSColor) {
        hideTask?.cancel()
        let host = NSHostingView(rootView: ColorBadge(hex: hex, color: Color(nsColor: color)))
        host.frame.size = host.fittingSize

        let panel = badge ?? makePanel()
        badge = panel
        panel.contentView = host
        let mouse = NSEvent.mouseLocation
        var origin = NSPoint(x: mouse.x + 14, y: mouse.y - host.frame.height - 14)
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) {
            let visible = screen.visibleFrame
            origin.x = min(max(origin.x, visible.minX + 4), visible.maxX - host.frame.width - 4)
            origin.y = min(max(origin.y, visible.minY + 4), visible.maxY - host.frame.height - 4)
        }
        panel.setFrame(NSRect(origin: origin, size: host.frame.size), display: true)
        panel.orderFrontRegardless()

        hideTask = Task {
            try? await Task.sleep(for: .milliseconds(1400))
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
        }
    }

    private static func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isReleasedWhenClosed = false
        return panel
    }
}

// MARK: - Live magnifier

/// The magnifier that shows the color code under it while hovering. It
/// grabs the few pixels around the pointer with ScreenCaptureKit, leaving
/// out the app's own windows so it never magnifies itself.
///
/// While it's up the app is briefly in front (so it can hide the pointer
/// and hear Escape); the app that was in front gets the keyboard back after.
@available(macOS 14.0, *)
@MainActor
final class LiveColorPicker {
    static let shared = LiveColorPicker()

    static let pixels = LoupeMetrics.pixels
    static let cellSize = LoupeMetrics.cellSize

    private(set) var isActive = false
    private let state = LoupeState()
    private var overlays: [NSPanel] = []
    private var loupe: NSPanel?
    private var monitors: [Any] = []
    private var refreshTimer: Timer?
    private var previousApp: NSRunningApplication?
    private var onPick: ((NSColor) -> Void)?

    private var filters: [CGDirectDisplayID: SCContentFilter] = [:]
    private var content: SCShareableContent?
    private var isCapturing = false
    private var lastCapturedPoint: NSPoint?
    private var lastCaptureTime = Date.distantPast
    private var cursorHidden = false

    private init() {}

    func start(onPick: @escaping (NSColor) -> Void) {
        guard !isActive else { return }
        isActive = true
        self.onPick = onPick
        state.reset()

        let front = NSWorkspace.shared.frontmostApplication
        previousApp = front?.processIdentifier == getpid() ? nil : front
        NSApp.activate(ignoringOtherApps: true)

        for screen in NSScreen.screens {
            let overlay = OverlayPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            overlay.level = .screenSaver
            overlay.isOpaque = false
            // Next to invisible, but enough to catch the click instead of the
            // app underneath.
            overlay.backgroundColor = NSColor(white: 0, alpha: 0.002)
            overlay.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            overlay.acceptsMouseMovedEvents = true
            overlay.isReleasedWhenClosed = false
            overlay.setFrame(screen.frame, display: false)
            overlay.orderFrontRegardless()
            overlays.append(overlay)
        }
        overlays.first?.makeKey()

        let loupe = self.loupe ?? makeLoupe()
        self.loupe = loupe
        loupe.appearance = AppTheme.current.appearance
        moveLoupe(to: NSEvent.mouseLocation)
        loupe.orderFrontRegardless()

        NSCursor.hide()
        cursorHidden = true

        monitors.append(NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            self?.pointerMoved()
            return event
        } as Any)
        // In case macOS kept the other app in front: its pointer moves too.
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { [weak self] _ in
            self?.pointerMoved()
        }) {
            monitors.append(global)
        }
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] _ in
            self?.choose()
            return nil
        } as Any)
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown]) { [weak self] _ in
            self?.finish(with: nil)
            return nil
        } as Any)
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            self?.handleKey(event) ?? true ? nil : event
        } as Any)
        NotificationCenter.default.addObserver(self, selector: #selector(appResigned), name: NSApplication.didResignActiveNotification, object: nil)

        // Picks up changes under a still pointer (video, a blinking caret).
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer

        Task {
            // Listed after the panels are up, so the app's windows are in the
            // list to be left out.
            content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            refresh(force: true)
        }
    }

    // MARK: Events

    private func pointerMoved() {
        moveLoupe(to: NSEvent.mouseLocation)
        refresh()
    }

    /// ⏎ or Space picks, Escape cancels, arrows move the pointer one pixel
    /// (⇧ for ten). Returns whether the key was handled.
    private func handleKey(_ event: NSEvent) -> Bool {
        switch event.keyCode {
            case 53: finish(with: nil)
            case 36, 76, 49: choose()
            case 123, 124, 125, 126:
                let step = (NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }?.backingScaleFactor ?? 2)
                let distance = (event.modifierFlags.contains(.shift) ? 10 : 1) / step
                var point = NSEvent.mouseLocation
                switch event.keyCode {
                    case 123: point.x -= distance
                    case 124: point.x += distance
                    case 125: point.y -= distance
                    default: point.y += distance
                }
                let primaryHeight = NSScreen.screens.first?.frame.maxY ?? 0
                CGWarpMouseCursorPosition(CGPoint(x: point.x, y: primaryHeight - point.y))
                pointerMoved()
            default: return false
        }
        return true
    }

    @objc private func appResigned() {
        finish(with: nil)
    }

    private func choose() {
        if let color = state.color, state.point == Self.pixelPoint(NSEvent.mouseLocation) {
            finish(with: color)
            return
        }
        // Clicked before the magnifier caught up: grab this spot first.
        Task {
            await capture(at: NSEvent.mouseLocation)
            finish(with: state.color)
        }
    }

    private func finish(with color: NSColor?) {
        guard isActive else { return }
        isActive = false
        refreshTimer?.invalidate()
        refreshTimer = nil
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        NotificationCenter.default.removeObserver(self, name: NSApplication.didResignActiveNotification, object: nil)
        overlays.forEach { $0.orderOut(nil) }
        overlays = []
        loupe?.orderOut(nil)
        if cursorHidden {
            NSCursor.unhide()
            cursorHidden = false
        }
        filters = [:]
        content = nil
        lastCapturedPoint = nil
        previousApp?.activate()
        previousApp = nil
        let onPick = self.onPick
        self.onPick = nil
        if let color { onPick?(color) }
    }

    // MARK: Capture

    private func refresh(force: Bool = false) {
        guard isActive, !isCapturing, content != nil else { return }
        let point = NSEvent.mouseLocation
        let moved = lastCapturedPoint.map { Self.pixelPoint($0) != Self.pixelPoint(point) } ?? true
        guard force || moved || Date().timeIntervalSince(lastCaptureTime) > 0.25 else { return }
        Task { await capture(at: point) }
    }

    private func capture(at point: NSPoint) async {
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) }),
              let displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let filter = filter(for: displayID) else { return }
        isCapturing = true
        defer { isCapturing = false }

        let scale = screen.backingScaleFactor
        let n = Self.pixels
        let half = n / 2
        let widthPixels = Int(screen.frame.width * scale)
        let heightPixels = Int(screen.frame.height * scale)
        let px = Int(((point.x - screen.frame.minX) * scale).rounded(.down))
        let py = Int(((screen.frame.maxY - point.y) * scale).rounded(.down))
        // Kept inside the display; near an edge the middle pixel moves off
        // center instead.
        let originX = min(max(px - half, 0), max(widthPixels - n, 0))
        let originY = min(max(py - half, 0), max(heightPixels - n, 0))

        let configuration = SCStreamConfiguration()
        configuration.sourceRect = CGRect(x: CGFloat(originX) / scale, y: CGFloat(originY) / scale,
                                          width: CGFloat(n) / scale, height: CGFloat(n) / scale)
        configuration.width = n
        configuration.height = n
        configuration.showsCursor = false
        configuration.colorSpaceName = CGColorSpace.sRGB
        configuration.captureResolution = .best

        guard let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration),
              isActive || onPick != nil else { return }
        let center = (x: min(max(px - originX, 0), n - 1), y: min(max(py - originY, 0), n - 1))
        lastCapturedPoint = point
        lastCaptureTime = Date()
        state.update(image: image, center: center, color: Self.color(in: image, x: center.x, y: center.y), point: Self.pixelPoint(point))
    }

    private func filter(for displayID: CGDirectDisplayID) -> SCContentFilter? {
        if let filter = filters[displayID] { return filter }
        guard let content, let display = content.displays.first(where: { $0.displayID == displayID }) else { return nil }
        let ownApps = content.applications.filter { $0.processID == getpid() }
        let filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
        filters[displayID] = filter
        return filter
    }

    /// Identifies the screen pixel under `point`, to tell whether the
    /// pointer has moved onto another one.
    private static func pixelPoint(_ point: NSPoint) -> NSPoint {
        let scale = NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) }?.backingScaleFactor ?? 1
        return NSPoint(x: (point.x * scale).rounded(.down), y: (point.y * scale).rounded(.down))
    }

    private static func color(in image: CGImage, x: Int, y: Int) -> NSColor? {
        guard let pixel = image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var bytes = [UInt8](repeating: 0, count: 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard drawn else { return nil }
        return NSColor(srgbRed: CGFloat(bytes[0]) / 255, green: CGFloat(bytes[1]) / 255, blue: CGFloat(bytes[2]) / 255, alpha: 1)
    }

    // MARK: Loupe window

    private static let padding: CGFloat = 8
    private static let labelHeight: CGFloat = 26
    private static let spacing: CGFloat = 6
    private static var loupeDiameter: CGFloat { CGFloat(pixels) * cellSize }
    private static var panelSize: NSSize {
        NSSize(width: loupeDiameter + padding * 2,
               height: padding + loupeDiameter + spacing + labelHeight + padding)
    }

    private func makeLoupe() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: Self.panelSize),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isReleasedWhenClosed = false
        panel.sharingType = .none
        let host = NSHostingView(rootView: LoupeView(state: state).appLocalized())
        host.frame = NSRect(origin: .zero, size: Self.panelSize)
        panel.contentView = host
        return panel
    }

    /// Centres the magnifier on the pointer, with the code below it.
    private func moveLoupe(to point: NSPoint) {
        guard let loupe else { return }
        let size = Self.panelSize
        let centerFromTop = Self.padding + Self.loupeDiameter / 2
        loupe.setFrameOrigin(NSPoint(x: point.x - size.width / 2, y: point.y + centerFromTop - size.height))
    }
}

/// Sizes of the magnifier.
private enum LoupeMetrics {
    /// Pixels across the magnifier, odd so one sits in the middle.
    static let pixels = 15
    static let cellSize: CGFloat = 9
}

/// Takes the keyboard while the app is in front, for Escape and the arrows.
private final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// What the magnifier shows.
@MainActor
private final class LoupeState: ObservableObject {
    @Published private(set) var image: CGImage?
    @Published private(set) var center = (x: LoupeMetrics.pixels / 2, y: LoupeMetrics.pixels / 2)
    @Published private(set) var color: NSColor?
    @Published private(set) var hex = ""
    private(set) var point: NSPoint?

    func reset() {
        image = nil
        color = nil
        hex = ""
        point = nil
        center = (LoupeMetrics.pixels / 2, LoupeMetrics.pixels / 2)
    }

    func update(image: CGImage, center: (x: Int, y: Int), color: NSColor?, point: NSPoint) {
        self.image = image
        if self.center != center { self.center = center }
        self.color = color
        self.hex = color.flatMap(PickedColor.hex(for:)) ?? ""
        self.point = point
    }
}

private struct LoupeView: View {
    @ObservedObject var state: LoupeState

    private let cell = LoupeMetrics.cellSize
    private var diameter: CGFloat { CGFloat(LoupeMetrics.pixels) * cell }

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .topLeading) {
                Group {
                    if let image = state.image {
                        Image(decorative: image, scale: 1)
                            .resizable()
                            .interpolation(.none)
                    } else {
                        Color(nsColor: .windowBackgroundColor)
                    }
                }
                .frame(width: diameter, height: diameter)

                // The pixel that will be picked.
                Rectangle()
                    .strokeBorder(Color.black.opacity(0.85), lineWidth: 1)
                    .background(Rectangle().strokeBorder(Color.white, lineWidth: 2.5))
                    .frame(width: cell + 2, height: cell + 2)
                    .offset(x: CGFloat(state.center.x) * cell - 1, y: CGFloat(state.center.y) * cell - 1)
            }
            .frame(width: diameter, height: diameter)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 2))
            .overlay(Circle().strokeBorder(Color.black.opacity(0.25), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.35), radius: 4, y: 2)

            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Color(nsColor: state.color ?? .clear))
                    .frame(width: 14, height: 14)
                    .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(Color.primary.opacity(0.25)))
                Text(state.hex.isEmpty ? "#······" : state.hex)
                    .font(.app(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(state.hex.isEmpty ? .secondary : .primary)
            }
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12)))
            .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
        }
        .padding(8)
        .frame(width: diameter + 16, height: diameter + 16 + 6 + 26, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.hex)
    }
}

private struct ColorBadge: View {
    let hex: String
    let color: Color

    var body: some View {
        HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(color)
                .frame(width: 16, height: 16)
                .overlay {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.2))
                }
            Text(hex)
                .font(.app(size: 12, weight: .semibold, design: .monospaced))
            Text(localized("common.copied"))
                .font(.app(size: 12))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.regularMaterial, in: Capsule())
        .overlay { Capsule().strokeBorder(Color.primary.opacity(0.1)) }
        .padding(8)
        .shadow(color: .black.opacity(0.2), radius: 6, y: 2)
    }
}

/// The ways a picked color can be written. Hex is the default; Settings
/// picks another for ⇧⌘C, and every color in the clipboard history can be
/// pasted in any of them.
nonisolated enum ColorFormat: String, CaseIterable, Identifiable, Sendable {
    case hex, rgb, uiColor

    static let storageKey = "colorPickerFormat"

    static var preferred: ColorFormat {
        UserDefaults.standard.string(forKey: storageKey).flatMap(ColorFormat.init(rawValue:)) ?? .hex
    }

    var id: String { rawValue }

    var title: String {
        switch self {
            case .hex: "HEX"
            case .rgb: "RGB"
            case .uiColor: "UIColor"
        }
    }

    /// `#1E90FF`, `rgb(30, 144, 255)` or
    /// `UIColor(red: 0.118, green: 0.565, blue: 1.000, alpha: 1.0)`.
    func string(for color: NSColor) -> String? {
        guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
        let components = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent].map { min(max($0, 0), 1) }
        let alpha = min(max(rgb.alphaComponent, 0), 1)
        let bytes = components.map { Int(($0 * 255).rounded()) }
        switch self {
            case .hex:
                let code = String(format: "#%02X%02X%02X", bytes[0], bytes[1], bytes[2])
                return alpha < 1 ? code + String(format: "%02X", Int((alpha * 255).rounded())) : code
            case .rgb:
                return alpha < 1
                    ? "rgba(\(bytes[0]), \(bytes[1]), \(bytes[2]), \(Self.decimal(alpha, places: 2)))"
                    : "rgb(\(bytes[0]), \(bytes[1]), \(bytes[2]))"
            case .uiColor:
                let parts = components.map { Self.decimal($0, places: 3) }
                return "UIColor(red: \(parts[0]), green: \(parts[1]), blue: \(parts[2]), alpha: \(Self.decimal(alpha, places: 1)))"
        }
    }

    private static func decimal(_ value: CGFloat, places: Int) -> String {
        String(format: "%.\(places)f", locale: Locale(identifier: "en_US_POSIX"), Double(value))
    }
}

/// Recognises text that is just a color, for the swatches in the clipboard
/// history: `#RGB`, `#RRGGBB`, `#RRGGBBAA` (with or without `#`, `0x` too),
/// `rgb(…)`/`rgba(…)` and `hsl(…)`/`hsla(…)`.
nonisolated enum PickedColor {
    static func hex(for color: NSColor) -> String? {
        guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
        func byte(_ value: CGFloat) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(rgb.redComponent), byte(rgb.greenComponent), byte(rgb.blueComponent))
    }

    /// The color `text` names, or `nil`. Cheap to call on any copied text:
    /// anything longer than a color code is rejected straight away.
    static func parse(_ text: String) -> NSColor? {
        guard text.utf8.count <= 48 else { return nil }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty, !value.contains("\n") else { return nil }

        if value.hasPrefix("rgb") { return parseFunction(value, prefixes: ["rgba(", "rgb("], hsl: false) }
        if value.hasPrefix("hsl") { return parseFunction(value, prefixes: ["hsla(", "hsl("], hsl: true) }

        var digits = Substring(value)
        if digits.hasPrefix("#") {
            digits = digits.dropFirst()
        } else if digits.hasPrefix("0x") {
            digits = digits.dropFirst(2)
        } else if digits.count != 6 || digits.allSatisfy(\.isNumber) || digits.allSatisfy(\.isLetter) {
            // A bare code only when it's six characters mixing digits and
            // letters, so numbers ("123456") and words ("decade") aren't
            // mistaken for colors.
            return nil
        }
        guard [3, 4, 6, 8].contains(digits.count), digits.allSatisfy(\.isHexDigit),
              let number = UInt64(digits, radix: 16) else { return nil }

        let r, g, b, a: Double
        switch digits.count {
            case 3, 4:
                let n = digits.count == 4 ? number >> 4 : number
                r = Double((n >> 8) & 0xF) / 15
                g = Double((n >> 4) & 0xF) / 15
                b = Double(n & 0xF) / 15
                a = digits.count == 4 ? Double(number & 0xF) / 15 : 1
            default:
                let n = digits.count == 8 ? number >> 8 : number
                r = Double((n >> 16) & 0xFF) / 255
                g = Double((n >> 8) & 0xFF) / 255
                b = Double(n & 0xFF) / 255
                a = digits.count == 8 ? Double(number & 0xFF) / 255 : 1
        }
        return NSColor(srgbRed: r, green: g, blue: b, alpha: a)
    }

    private static func parseFunction(_ value: String, prefixes: [String], hsl: Bool) -> NSColor? {
        guard let prefix = prefixes.first(where: value.hasPrefix), value.hasSuffix(")") else { return nil }
        let inner = value.dropFirst(prefix.count).dropLast()
        let parts = inner
            .replacingOccurrences(of: "/", with: " ")
            .split(whereSeparator: { $0 == "," || $0 == " " })
            .map(String.init)
        guard parts.count == 3 || parts.count == 4 else { return nil }

        func number(_ part: String, scale: Double) -> Double? {
            if part.hasSuffix("%") {
                return Double(part.dropLast()).map { $0 / 100 }
            }
            let trimmed = part.hasSuffix("deg") ? String(part.dropLast(3)) : part
            return Double(trimmed).map { $0 / scale }
        }
        let alpha = parts.count == 4 ? number(parts[3], scale: 1) : 1
        guard let alpha, (0...1).contains(alpha) else { return nil }

        if hsl {
            guard let hue = number(parts[0], scale: 360),
                  let saturation = number(parts[1], scale: 100),
                  let lightness = number(parts[2], scale: 100) else { return nil }
            // HSL to HSB, which NSColor takes.
            let brightness = lightness + saturation * min(lightness, 1 - lightness)
            let hsbSaturation = brightness == 0 ? 0 : 2 * (1 - lightness / brightness)
            return NSColor(
                colorSpace: .sRGB,
                hue: hue.truncatingRemainder(dividingBy: 1),
                saturation: min(max(hsbSaturation, 0), 1),
                brightness: min(max(brightness, 0), 1),
                alpha: alpha
            )
        }
        guard let r = number(parts[0], scale: 255),
              let g = number(parts[1], scale: 255),
              let b = number(parts[2], scale: 255),
              [r, g, b].allSatisfy({ (0...1).contains($0) }) else { return nil }
        return NSColor(srgbRed: r, green: g, blue: b, alpha: alpha)
    }
}
