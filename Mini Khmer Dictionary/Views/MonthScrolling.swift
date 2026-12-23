//
//  MonthScrolling.swift
//  Mini Khmer Dictionary
//

import AppKit
import Combine
import SwiftUI

/// Where each month sits in the scrolling list. Months are numbered
/// `year * 12 + month - 1`; heights are worked out rather than measured, so
/// any month can be scrolled to without laying out the ones before it.
struct MonthLayout: Equatable {
    static let titleHeight: CGFloat = 34
    static let gap: CGFloat = 12
    /// Ten years either side.
    private static let reach = 120

    let first: Int
    let rowHeight: CGFloat
    let firstWeekday: Int
    private let tops: [CGFloat]
    private let weekCounts: [Int]

    init(around month: Int, rowHeight: CGFloat, firstWeekday: Int) {
        first = month - Self.reach
        self.rowHeight = rowHeight
        self.firstWeekday = firstWeekday
        let calendar = KhmerDateText.calendar
        var tops: [CGFloat] = [0]
        var counts: [Int] = []
        for index in first...(month + Self.reach) {
            let start = CalendarDay(year: index / 12, month: index % 12 + 1, day: 1).date()
            let leading = (calendar.component(.weekday, from: start) - firstWeekday + 7) % 7
            let length = calendar.range(of: .day, in: .month, for: start)?.count ?? 30
            let weeks = (leading + length + 6) / 7
            counts.append(weeks)
            tops.append(tops.last! + Self.titleHeight + CGFloat(weeks) * rowHeight + Self.gap)
        }
        self.tops = tops
        weekCounts = counts
    }

    var months: Range<Int> { first..<(first + weekCounts.count) }
    var height: CGFloat { tops.last ?? 0 }

    func top(of month: Int) -> CGFloat { tops[clamp(month) - first] }
    func gridTop(of month: Int) -> CGFloat { top(of: month) + Self.titleHeight }
    func weeks(in month: Int) -> Int { weekCounts[clamp(month) - first] }

    /// The month at a height in the list.
    func month(at y: CGFloat) -> Int {
        var low = 0, high = weekCounts.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if tops[middle] <= y { low = middle } else { high = middle - 1 }
        }
        return first + low
    }

    private func clamp(_ month: Int) -> Int { min(max(month, first), first + weekCounts.count - 1) }
}

extension CalendarDay {
    var monthNumber: Int { year * 12 + month - 1 }
}

/// Follows and moves the scrolling list of months. The scrolling itself is
/// the Mac's own; this watches it, and glides to a month when asked.
@MainActor
final class MonthTimeline: ObservableObject {
    @Published private(set) var layout: MonthLayout
    /// The months on screen, and a little beyond so they are ready.
    @Published private(set) var visible: Range<Int>

    /// Called with the month showing as the user scrolls.
    var onMonth: (Int) -> Void = { _ in }
    /// Called as the list scrolls under a drag held near its edge.
    var onDragScroll: () -> Void = {}
    var reduceMotion = false

    private weak var scrollView: NSScrollView?
    private var observers: [NSObjectProtocol] = []
    private var pending: CalendarReveal?
    /// The height being glided to, and how fast.
    private var target: CGFloat?
    private var velocity: CGFloat = 0
    /// Points a second while a drag is held near an edge.
    private var dragSpeed: CGFloat = 0
    private var isMoving = false
    /// Whether the views are about to be told what is on screen.
    private var isPublishing = false
    private var ticker: Any?
    private var lastTick = 0.0

    init(rowHeight: CGFloat) {
        let month = CalendarDay(Date()).monthNumber
        layout = MonthLayout(around: month, rowHeight: rowHeight, firstWeekday: WeekStart.current.rawValue)
        visible = month..<(month + 2)
    }

    var offset: CGFloat { scrollView?.contentView.bounds.minY ?? 0 }
    var height: CGFloat { scrollView?.contentView.bounds.height ?? 0 }

    func attach(_ scrollView: NSScrollView?) {
        guard scrollView !== self.scrollView else { return }
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        self.scrollView = scrollView
        guard let clip = scrollView?.contentView else { return }
        clip.postsBoundsChangedNotifications = true
        clip.postsFrameChangedNotifications = true
        for name in [NSView.boundsDidChangeNotification, NSView.frameDidChangeNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: clip, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.scrolled() }
            })
        }
        scrolled()
    }

    private func scrolled() {
        guard height > 0 else { return }
        if let pending {
            // First shown: a whole month, not just the day asked for.
            self.pending = nil
            reveal(CalendarReveal(id: pending.id, first: pending.first, last: pending.last, wholeMonth: true, glides: false))
            return
        }
        if !isMoving { target = nil }  // the user took over
        // The list also moves while SwiftUI is laying it out, when nothing
        // may be published: tell the views just after.
        guard !isPublishing else { return }
        isPublishing = true
        DispatchQueue.main.async { [weak self] in self?.publish() }
    }

    private func publish() {
        isPublishing = false
        guard height > 0 else { return }
        let shown = layout.month(at: offset - 250)..<(layout.month(at: offset + height + 250) + 1)
        if shown != visible { visible = shown }
        if target == nil { onMonth(layout.month(at: offset + 60)) }
    }

    func weekStartChanged(to start: WeekStart, showing month: Int) {
        guard start.rawValue != layout.firstWeekday else { return }
        layout = MonthLayout(around: month, rowHeight: layout.rowHeight, firstWeekday: start.rawValue)
        // The list takes its new height first.
        DispatchQueue.main.async { self.move(to: self.layout.gridTop(of: month), glides: false) }
    }

    // MARK: - Going to a month

    func reveal(_ request: CalendarReveal) {
        guard scrollView != nil, height > 0 else { pending = request; return }
        let month = request.first.monthNumber
        if !layout.months.contains(month) || !layout.months.contains(request.last.monthNumber) {
            DispatchQueue.main.async {
                self.layout = MonthLayout(around: month, rowHeight: self.layout.rowHeight, firstWeekday: self.layout.firstWeekday)
                self.visible = month..<(month + 2)
                // The list takes its new height first.
                DispatchQueue.main.async { self.move(to: self.layout.gridTop(of: month), glides: false) }
            }
            return
        }
        let start = rowTop(of: request.first), end = rowTop(of: request.last) + layout.rowHeight
        var goal = request.wholeMonth ? layout.gridTop(of: month) : target ?? offset
        if end > goal + height { goal = end - height }
        if start < goal { goal = start }
        move(to: goal, glides: request.glides)
    }

    private func rowTop(of day: CalendarDay) -> CGFloat {
        let month = day.monthNumber
        let weekday = KhmerDateText.calendar.component(.weekday, from: CalendarDay(year: day.year, month: day.month, day: 1).date())
        let leading = (weekday - layout.firstWeekday + 7) % 7
        return layout.gridTop(of: month) + CGFloat((leading + day.day - 1) / 7) * layout.rowHeight
    }

    private func move(to y: CGFloat, glides: Bool) {
        let goal = min(max(y, 0), max(layout.height - height, 0))
        guard glides, !reduceMotion else {
            target = nil
            setOffset(goal)
            return
        }
        guard abs(goal - offset) > 0.5 else { return }
        target = goal
        // Far away, start a screen and a half short: the same quick glide.
        let far = height * 1.5
        if abs(goal - offset) > far { setOffset(goal - (goal > offset ? far : -far)) }
        startTicking()
    }

    private func setOffset(_ y: CGFloat) {
        guard let scrollView else { return }
        isMoving = true
        scrollView.contentView.setBoundsOrigin(NSPoint(x: scrollView.contentView.bounds.minX, y: y))
        scrollView.reflectScrolledClipView(scrollView.contentView)
        isMoving = false
    }

    // MARK: - Scrolling under a drag

    /// Scrolls on while a drag is held near the top or bottom, faster the
    /// nearer the edge. Nil ends it.
    func dragged(to y: CGFloat?) {
        let edge: CGFloat = 34
        guard let y, height > 0 else { dragSpeed = 0; return }
        if y < edge {
            dragSpeed = -min((edge - y) / edge, 1.5) * 420
        } else if y > height - edge {
            dragSpeed = min((y - height + edge) / edge, 1.5) * 420
        } else {
            dragSpeed = 0
        }
        if dragSpeed != 0 { target = nil; startTicking() }
    }

    // MARK: - Frames

    private func startTicking() {
        guard ticker == nil else { return }
        lastTick = CACurrentMediaTime()
        velocity = 0
        if #available(macOS 14.0, *), let scrollView {
            let link = scrollView.displayLink(target: self, selector: #selector(tick))
            link.add(to: .main, forMode: .common)
            ticker = link
        } else {
            let timer = Timer(timeInterval: 1 / 60, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
            RunLoop.main.add(timer, forMode: .common)
            ticker = timer
        }
    }

    private func stopTicking() {
        if #available(macOS 14.0, *) { (ticker as? CADisplayLink)?.invalidate() }
        (ticker as? Timer)?.invalidate()
        ticker = nil
        velocity = 0
    }

    @objc private func tick() {
        let now = CACurrentMediaTime()
        let elapsed = min(max(now - lastTick, 0.001), 1 / 30)
        lastTick = now
        if dragSpeed != 0 {
            setOffset(min(max(offset + dragSpeed * elapsed, 0), max(layout.height - height, 0)))
            onDragScroll()
        } else if let target {
            // A spring that never overshoots.
            let stiffness = 13.0
            let distance = offset - target
            let pull = (velocity + stiffness * distance) * elapsed
            let decay = exp(-stiffness * elapsed)
            let next = target + (distance + pull) * decay
            velocity = (velocity - stiffness * pull) * decay
            if abs(next - target) < 0.4, abs(velocity) < 8 {
                setOffset(target)
                self.target = nil
                stopTicking()
            } else {
                setOffset(next)
            }
        } else {
            stopTicking()
        }
    }
}

/// Finds the scroll view it is put in.
struct ScrollViewFinder: NSViewRepresentable {
    let timeline: MonthTimeline

    func makeNSView(context: Context) -> Finder { Finder(timeline: timeline) }
    func updateNSView(_ view: Finder, context: Context) {}

    final class Finder: NSView {
        private let timeline: MonthTimeline

        init(timeline: MonthTimeline) {
            self.timeline = timeline
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { timeline.attach(enclosingScrollView) }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

/// Follows the mouse over the list, which SwiftUI's own gestures lose track
/// of inside a scroll view, and shows the names of holidays under it.
struct MonthMouse: NSViewRepresentable {
    struct Tip: Equatable {
        /// Left and width as parts of the list's width.
        let column: Int
        let top: CGFloat
        let height: CGFloat
        let text: String
    }

    let timeline: MonthTimeline
    let tips: [Tip]
    let onTap: (CGPoint) -> Void
    /// Where the drag began and where it is, in the list.
    let onDrag: (CGPoint, CGPoint) -> Void
    let onEnd: () -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }

    func updateNSView(_ view: Catcher, context: Context) {
        view.mouse = self
        view.showTips()
    }

    final class Catcher: NSView {
        var mouse: MonthMouse?
        private var start: CGPoint?
        /// In the window, as the list may scroll under it.
        private var pointer = CGPoint.zero
        private var isDragging = false
        private var shown: [Tip] = []
        private var shownWidth: CGFloat = 0
        private var texts: [NSView.ToolTipTag: String] = [:]

        override var isFlipped: Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func layout() {
            super.layout()
            showTips()
        }

        override func mouseDown(with event: NSEvent) {
            finish()
            start = convert(event.locationInWindow, from: nil)
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start else { return }
            pointer = event.locationInWindow
            let point = convert(pointer, from: nil)
            if !isDragging {
                guard hypot(point.x - start.x, point.y - start.y) >= 4 else { return }
                isDragging = true
                mouse?.timeline.onDragScroll = { [weak self] in self?.follow() }
            }
            follow()
            if let clip = enclosingScrollView?.contentView {
                mouse?.timeline.dragged(to: clip.convert(pointer, from: nil).y - clip.bounds.minY)
            }
        }

        override func mouseUp(with event: NSEvent) {
            if let start, !isDragging { mouse?.onTap(start) }
            finish()
        }

        override func viewWillMove(toWindow window: NSWindow?) {
            super.viewWillMove(toWindow: window)
            if window == nil { finish() }
        }

        private func follow() {
            guard let start, isDragging else { return }
            mouse?.onDrag(start, convert(pointer, from: nil))
        }

        private func finish() {
            if isDragging {
                mouse?.timeline.dragged(to: nil)
                mouse?.onEnd()
            }
            start = nil
            isDragging = false
        }

        func showTips() {
            guard let tips = mouse?.tips, tips != shown || bounds.width != shownWidth else { return }
            shown = tips
            shownWidth = bounds.width
            removeAllToolTips()
            texts = [:]
            let width = bounds.width / 7
            for tip in tips {
                let tag = addToolTip(NSRect(x: CGFloat(tip.column) * width, y: tip.top, width: width, height: tip.height), owner: self, userData: nil)
                texts[tag] = tip.text
            }
        }

        @objc func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData: UnsafeMutableRawPointer?) -> String {
            texts[tag] ?? ""
        }
    }
}
