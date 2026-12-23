//
//  MonthGrid.swift
//  Mini Khmer Dictionary
//

import AppKit
import SwiftUI

/// A month's squares, with today, the selected day and VoiceOver's view of
/// them. Equatable, so scrolling and planning leave don't redraw months that
/// haven't changed.
struct MonthGrid: View, Equatable {
    let days: [KhmerMonthDay]
    let today: CalendarDay
    /// Nil in the other months, and while leave is planned.
    let selected: CalendarDay?
    let leave: LeavePlan?
    let animation: Animation?
    let onSelect: (CalendarDay) -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.days == rhs.days && lhs.today == rhs.today && lhs.selected == rhs.selected
            && lhs.leave == rhs.leave
    }

    var body: some View {
        let weeks = days.count / 7
        ZStack {
            if let index = index(of: today) {
                GridSquare(index: index, weeks: weeks, inset: 2).fill(Color.primary.opacity(0.1))
            }
            if let selected, let index = index(of: selected) {
                // One highlight that glides to whichever day is picked.
                GridSquare(index: index, weeks: weeks, inset: 2).fill(Color.accentColor.opacity(0.12))
                    .overlay(GridSquare(index: index, weeks: weeks, inset: 3).stroke(Color.accentColor, lineWidth: 2))
                    .animation(animation, value: index)
                    .transition(.opacity)
            }
            MonthLabels(days: days, ink: nil).equatable()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityChildren { accessibleDays }
    }

    private func index(of day: CalendarDay) -> Int? {
        days.firstIndex { $0.isInMonth && $0.day == day }
    }

    private var accessibleDays: some View {
        VStack(spacing: 0) {
            ForEach(0..<(days.count / 7), id: \.self) { week in
                HStack(spacing: 0) {
                    ForEach(days[(week * 7)..<(week * 7 + 7)]) { square in
                        Rectangle()
                            .accessibilityHidden(!square.isInMonth)
                            .accessibilityLabel(label(of: square))
                            .accessibilityAddTraits(isPicked(square.day) ? [.isButton, .isSelected] : .isButton)
                            .accessibilityAction { onSelect(square.day) }
                    }
                }
            }
        }
    }

    private func isPicked(_ day: CalendarDay) -> Bool {
        leave?.contains(day) ?? (day == selected)
    }

    private func label(of square: KhmerMonthDay) -> String {
        ([String(square.day.day), square.lunarLabel, square.moonNote].compactMap { $0 } + square.holidays.map(\.khmerName))
            .joined(separator: ", ")
    }
}

/// Every date of a month, drawn in one go: far quicker to bring in than a
/// view for each of its hundred or so labels.
struct MonthLabels: View, Equatable {
    let days: [KhmerMonthDay]
    /// One colour for everything, to lay over a plan. When nil, days are
    /// coloured by kind.
    let ink: Color?

    var body: some View {
        Canvas { context, size in
            let weeks = max(days.count / 7, 1)
            let cell = CGSize(width: size.width / 7, height: size.height / CGFloat(weeks))
            var icon = context.resolve(HolyDayIcon.drawing)
            if let ink { icon.shading = .color(ink) }
            for (index, square) in days.enumerated() where square.isInMonth {
                let center = CGPoint(x: (CGFloat(index % 7) + 0.5) * cell.width, y: (CGFloat(index / 7) + 0.5) * cell.height)
                draw(square, icon: icon, center: center, width: cell.width - 3, in: context)
            }
        }
    }

    private func draw(_ square: KhmerMonthDay, icon: GraphicsContext.ResolvedImage, center: CGPoint, width: CGFloat, in context: GraphicsContext) {
        let color: Color = switch square.tone {
        case .holiday: .red
        case .observance: .blue
        case .plain: .primary
        }
        let faint = ink?.opacity(0.75)
        let proposal = CGSize(width: 200, height: 60)
        let day = context.resolve(Text("\(square.day.day)")
            .font(.app(size: 16, weight: .semibold, design: .rounded))
            .foregroundColor(ink ?? color))
        let daySize = day.measure(in: proposal)
        let small = [
            (square.lunarLabel, CGFloat(9.5), faint ?? (square.tone == .plain ? .secondary : color)),
            (square.moonNote ?? "", CGFloat(8.5), faint ?? .secondary),
        ]
        .filter { !$0.0.isEmpty }
        .map { text, points, color in
            let text = context.resolve(Text(text).font(.app(size: points)).foregroundColor(color))
            return (text: text, size: text.measure(in: proposal))
        }

        var y = center.y - (daySize.height + small.reduce(0) { $0 + $1.size.height }) / 2
        if square.isHolyDay {
            let height: CGFloat = 15
            let iconWidth = height * icon.size.width / max(icon.size.height, 1)
            let left = center.x - (iconWidth + 1 + daySize.width) / 2
            context.draw(icon, in: CGRect(x: left, y: y + (daySize.height - height) / 2, width: iconWidth, height: height))
            context.draw(day, at: CGPoint(x: left + iconWidth + 1, y: y), anchor: .topLeading)
        } else {
            context.draw(day, at: CGPoint(x: center.x, y: y), anchor: .top)
        }
        y += daySize.height
        for line in small {
            var place = context
            place.translateBy(x: center.x, y: y)
            let scale = min(1, width / max(line.size.width, 1))
            place.scaleBy(x: scale, y: scale)
            place.draw(line.text, at: .zero, anchor: .top)
            y += line.size.height
        }
    }
}

/// One square of the grid, which can glide to another.
private nonisolated struct GridSquare: Shape {
    var column: Double
    var row: Double
    let weeks: Int
    let inset: CGFloat

    init(index: Int, weeks: Int, inset: CGFloat) {
        column = Double(index % 7)
        row = Double(index / 7)
        self.weeks = weeks
        self.inset = inset
    }

    var animatableData: AnimatablePair<Double, Double> {
        get { .init(column, row) }
        set { (column, row) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        let size = CGSize(width: rect.width / 7, height: rect.height / CGFloat(max(weeks, 1)))
        let square = CGRect(x: CGFloat(column) * size.width, y: CGFloat(row) * size.height, width: size.width, height: size.height)
            .insetBy(dx: inset, dy: inset)
        return Path(roundedRect: square, cornerRadius: 9 - inset, style: .continuous)
    }
}
