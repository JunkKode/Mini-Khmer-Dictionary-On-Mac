//
//  MonthList.swift
//  Mini Khmer Dictionary
//

import SwiftUI

/// Every month in one scrolling list, each on its own under its name, so days
/// can be picked straight from one month into the next.
struct MonthList: View {
    @ObservedObject var model: CalendarModel
    @ObservedObject var timeline: MonthTimeline

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var width: CGFloat = 0
    /// The drag picking days of leave, or moving the ones picked.
    @State private var drag: LeaveDrag?
    /// How far the picked days lean toward the pointer before they jump to
    /// the next week, in rows.
    @State private var lean = 0.0

    private struct LeaveDrag {
        enum Action {
            case picking(from: CalendarDay)
            case moving(LeavePlan, from: Spot)
        }

        let action: Action
    }

    /// A square of the list.
    private struct Spot {
        let day: CalendarDay
        /// Beside the month's own days, where there is nothing to click.
        let isBlank: Bool
        let column: Int
        /// The first day of its week, even if in the month before.
        let weekStart: CalendarDay
        /// How far down its row, 0 to 1.
        let depth: Double
    }

    var body: some View {
        let layout = timeline.layout
        ScrollView(.vertical, showsIndicators: false) {
            ZStack(alignment: .top) {
                Color.clear.frame(height: layout.height)
                ForEach(Array(timeline.visible), id: \.self) { month in
                    section(month, layout: layout)
                        .offset(y: layout.top(of: month))
                }
            }
            .background(ScrollViewFinder(timeline: timeline))
            .overlay {
                MonthMouse(timeline: timeline, tips: tips(layout), onTap: { point in
                    guard let spot = spot(at: point), !spot.isBlank else { return }
                    withAnimation(springy) { model.select(spot.day) }
                }, onDrag: dragged, onEnd: endDrag)
            }
        }
        .background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { width = proxy.size.width }
                    .onChange(of: proxy.size.width) { width = $0 }
            }
        }
        .onAppear {
            timeline.reduceMotion = reduceMotion
            timeline.onMonth = { [model] in model.scrolled(to: $0) }
            timeline.reveal(model.reveal)
        }
        .onChange(of: reduceMotion) { timeline.reduceMotion = $0 }
        .onChange(of: model.reveal) { timeline.reveal($0) }
        .onChange(of: model.weekStart) { timeline.weekStartChanged(to: $0, showing: model.monthNumber) }
    }

    private var springy: Animation? {
        reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.86)
    }

    // MARK: - Months

    private func section(_ month: Int, layout: MonthLayout) -> some View {
        let days = model.days(inMonth: month)
        let leave = model.leave.flatMap { LeaveSegment($0, days: days) }
        return VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(KhmerDateText.months[month % 12])
                    .font(.app(size: 15, weight: .bold))
                Text("\(KhmerMonth.englishMonth(month % 12 + 1)) \(String(month / 12))")
                    .font(.app(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(height: MonthLayout.titleHeight)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            MonthGrid(
                days: days,
                today: model.today,
                selected: model.leave == nil && model.selected.monthNumber == month ? model.selected : nil,
                leave: leave == nil ? nil : model.leave,
                animation: springy
            ) { day in
                withAnimation(springy) { model.select(day) }
            }
            .equatable()
            .overlay { overlay(leave, days: days) }
            .frame(height: CGFloat(layout.weeks(in: month)) * layout.rowHeight)
        }
    }

    @ViewBuilder
    private func overlay(_ leave: LeaveSegment?, days: [KhmerMonthDay]) -> some View {
        if let leave {
            let position = leaning(leave.position)
            LeaveOverlay(
                position: position,
                off: leave.off,
                before: leave.before,
                after: leave.after,
                hasPicked: leave.hasPicked,
                weeks: days.count / 7,
                isLifted: drag != nil,
                reduceMotion: reduceMotion
            ) { ink in
                MonthLabels(days: days, ink: ink).equatable()
            }
            .animation(reduceMotion ? nil : LeaveMotion.glide, value: position)
            .id(leave.hasPicked)
            .transition(.opacity)
        }
    }

    private func leaning(_ position: LeavePosition) -> LeavePosition {
        var position = position
        position.row += lean
        return position
    }

    /// The names of the holidays on screen, over their squares.
    private func tips(_ layout: MonthLayout) -> [MonthMouse.Tip] {
        timeline.visible.flatMap { month in
            model.days(inMonth: month).enumerated().compactMap { index, square in
                guard square.isInMonth, !square.holidays.isEmpty else { return nil }
                return MonthMouse.Tip(column: index % 7, top: layout.gridTop(of: month) + CGFloat(index / 7) * layout.rowHeight,
                                      height: layout.rowHeight, text: square.holidays.map(\.khmerName).joined(separator: "\n"))
            }
        }
    }

    // MARK: - Planning leave

    /// Dragging across days picks them; dragging the picked days moves them.
    private func dragged(from start: CGPoint, to point: CGPoint) {
        if drag == nil {
            guard let spot = spot(at: start) else { return }
            if !spot.isBlank, let plan = model.leave, plan.contains(spot.day) {
                drag = LeaveDrag(action: .moving(plan, from: spot))
            } else {
                drag = LeaveDrag(action: .picking(from: spot.day))
            }
        }
        follow(point)
    }

    /// Brings the plan to the pointer.
    private func follow(_ point: CGPoint) {
        guard let drag, let spot = spot(at: point) else { return }
        switch drag.action {
        case .picking(let start):
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { model.planLeave(from: start, to: spot.day) }
        case .moving(let plan, let grabbed):
            var across = spot.column - grabbed.column
            // Days within one week stay within one.
            let firstColumn = grabbed.column - plan.first.days(to: grabbed.day)
            let lastColumn = firstColumn + plan.first.days(to: plan.last)
            if firstColumn >= 0, lastColumn <= 6 { across = min(max(across, -firstColumn), 6 - lastColumn) }
            model.moveLeave(plan, by: grabbed.weekStart.days(to: spot.weekStart) + across)
            let pull = reduceMotion ? 0 : min(max(spot.depth - grabbed.depth, -0.5), 0.5) * 0.3
            if pull != lean { lean = pull }
        }
    }

    private func endDrag() {
        if drag != nil { drag = nil }
        if lean != 0 { lean = 0 }
    }

    /// The square under a point of the list, or the nearest one.
    private func spot(at point: CGPoint) -> Spot? {
        guard width > 0 else { return nil }
        let layout = timeline.layout
        let y = point.y
        let month = layout.month(at: y)
        let days = model.days(inMonth: month)
        guard let first = days.first(where: \.isInMonth)?.day, let last = days.last(where: \.isInMonth)?.day else { return nil }
        let rows = Double((y - layout.gridTop(of: month)) / layout.rowHeight)
        let row = min(max(Int(rows.rounded(.down)), 0), days.count / 7 - 1)
        let column = min(max(Int(point.x / width * 7), 0), 6)
        let square = days[row * 7 + column]
        return Spot(day: min(max(square.day, first), last), isBlank: !square.isInMonth || rows < 0 || rows >= Double(days.count / 7),
                    column: column, weekStart: days[row * 7].day, depth: min(max(rows - Double(row), 0), 1))
    }
}

/// The part of a plan that falls in one month.
private struct LeaveSegment {
    let position: LeavePosition
    /// The month's days off, counted from the start of the anchor's week.
    let off: DaysOff
    let before: Int
    let after: Int
    /// False where only the days off around the leave reach this month.
    let hasPicked: Bool

    init?(_ plan: LeavePlan, days: [KhmerMonthDay]) {
        guard let square = days.first?.day,
              let monthStart = days.first(where: \.isInMonth)?.day,
              let monthEnd = days.last(where: \.isInMonth)?.day,
              plan.start <= monthEnd, plan.end >= monthStart else { return nil }
        let start = max(plan.start, monthStart), end = min(plan.end, monthEnd)
        let first = max(plan.first, monthStart), last = min(plan.last, monthEnd)
        hasPicked = first <= last
        if hasPicked {
            let anchor = min(max(plan.anchor, first), last)
            position = LeavePosition(anchor: anchor, first: first, last: last, firstSquare: square)
            // All of the month's, so they are in place before a drag gets there.
            let origin = square.days(to: anchor) / 7 * 7
            let weekday = KhmerDateText.calendar.component(.weekday, from: square.date()) - 1
            off = DaysOff(shares: Dictionary(uniqueKeysWithValues: days.enumerated().compactMap { index, day in
                let isWeekend = [0, 6].contains((weekday + index) % 7)
                return isWeekend || day.holidays.contains(where: \.isPublic) ? (index - origin, 1) : nil
            }))
            before = start.days(to: first)
            after = last.days(to: end)
        } else {
            position = LeavePosition(anchor: start, first: start, last: start, firstSquare: square)
            off = .zero
            before = 0
            after = start.days(to: end)
        }
    }
}
