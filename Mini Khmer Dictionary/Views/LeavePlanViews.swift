//
//  LeavePlanViews.swift
//  Mini Khmer Dictionary
//

import AppKit
import SwiftUI

enum LeaveMotion {
    /// The picked days, gliding from place to place.
    static let glide = Animation.spring(response: 0.34, dampingFraction: 0.86)
    /// The days off around them, a touch looser so they seem to be pulled along.
    static let reach = Animation.spring(response: 0.46, dampingFraction: 0.82)

    static let dayOff = Color(red: 1, green: 0.8, blue: 0.16)
    /// The picked days: near black, or near white in dark mode. Solid, unlike
    /// the label colours, so the yellow under it doesn't tint it.
    static let picked = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(white: 0.95, alpha: 1) : NSColor(white: 0.08, alpha: 1)
    })
    static let onPicked = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(white: 0.08, alpha: 1) : .white
    })
}

/// Where the picked days are on the grid, in squares: the anchor's row and
/// column, and how many days are picked before and after it.
nonisolated struct LeavePosition: Equatable, Sendable {
    var row: Double
    var column: Double
    var back: Double
    var forward: Double

    init(anchor: CalendarDay, first: CalendarDay, last: CalendarDay, firstSquare: CalendarDay) {
        let index = firstSquare.days(to: anchor)
        row = Double(index / 7)
        column = Double(index % 7)
        back = Double(first.days(to: anchor))
        forward = Double(anchor.days(to: last))
    }

    typealias Vector = AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>>

    var vector: Vector {
        get { Vector(.init(row, column), .init(back, forward)) }
        set {
            row = newValue.first.first
            column = newValue.first.second
            back = newValue.second.first
            forward = newValue.second.second
        }
    }
}

/// The squares that are off already, counted from the start of the anchor's
/// week, and how much of each is taken: none to all while one comes or goes.
/// They keep their columns, so the leave slides past them.
nonisolated struct DaysOff: VectorArithmetic, Sendable {
    var shares: [Int: Double] = [:]

    static let zero = DaysOff()

    static func + (lhs: Self, rhs: Self) -> Self {
        DaysOff(shares: lhs.shares.merging(rhs.shares, uniquingKeysWith: +))
    }

    static func - (lhs: Self, rhs: Self) -> Self {
        DaysOff(shares: lhs.shares.merging(rhs.shares.mapValues { -$0 }, uniquingKeysWith: +))
    }

    mutating func scale(by factor: Double) { shares = shares.mapValues { $0 * factor } }

    var magnitudeSquared: Double { shares.values.reduce(0) { $0 + $1 * $1 } }
}

/// The picked days to ask for; see `LeaveShape.pills`.
private nonisolated struct LeavePills: Shape {
    let shape: LeaveShape
    let off: DaysOff

    func path(in rect: CGRect) -> Path { shape.pills(in: rect, off: off) }
}

/// A run of days as one rounded outline that wraps from week to week, with
/// soft inner corners where the weeks meet. Only `before` and `after` animate
/// here; `position` is animated by `LeaveOverlay`, on its own spring.
nonisolated struct LeaveShape: Shape {
    var position: LeavePosition
    /// Days added on either side of the picked ones.
    var before = 0.0
    var after = 0.0
    let weeks: Int
    let inset: CGFloat
    let radius: CGFloat

    var animatableData: AnimatablePair<Double, Double> {
        get { .init(before, after) }
        set { (before, after) = (newValue.first, newValue.second) }
    }

    /// One week's part of the run, before insetting.
    private struct Band {
        /// Weeks after the anchor's.
        let row: Int
        var left, right, top, bottom: CGFloat
    }

    func path(in rect: CGRect) -> Path {
        let size = CGSize(width: rect.width / 7, height: rect.height / CGFloat(max(weeks, 1)))
        var path = Path()
        var piece: [Band] = []
        for band in bands(size: size) {
            // Weeks that share no column (Saturday, then Sunday) stay apart.
            if let above = piece.last, min(above.right, band.right) - max(above.left, band.left) < size.width * 0.3 {
                addOutline(of: piece, to: &path)
                piece = []
            }
            piece.append(band)
        }
        addOutline(of: piece, to: &path)
        return path.offsetBy(dx: rect.minX, dy: rect.minY)
    }

    /// The picked days that have to be asked for, as one pill for each run of
    /// them in a week, parted where a day is off already.
    func pills(in rect: CGRect, off: DaysOff) -> Path {
        let size = CGSize(width: rect.width / 7, height: rect.height / CGFloat(max(weeks, 1)))
        let column = min(max(position.column, 0), 6)
        let start = column - max(position.back, 0)
        let end = column + 1 + max(position.forward, 0)

        // What is left of the run between the days off.
        var runs: [(from: Double, to: Double)] = []
        var from = start
        for (square, share) in off.shares.sorted(by: { $0.key < $1.key }) where share > 0.01 {
            let middle = Double(square) + 0.5, half = min(share, 1) / 2
            guard middle + half > start, middle - half < end else { continue }
            if middle - half > from { runs.append((from, middle - half)) }
            from = max(from, middle + half)
        }
        if from < end { runs.append((from, end)) }

        var path = Path()
        for band in bands(size: size) {
            let base = Double(band.row) * 7
            for run in runs {
                let left = max(run.from - base, 0), right = min(run.to - base, 7)
                guard right - left > 0.02 else { continue }
                let pill = CGRect(x: left * size.width, y: band.top, width: (right - left) * size.width, height: band.bottom - band.top)
                let inset = min(inset, pill.width / 3, pill.height / 3)
                let shape = pill.insetBy(dx: inset, dy: inset)
                path.addPath(Path(roundedRect: shape, cornerRadius: min(radius, shape.width / 2, shape.height / 2), style: .continuous))
            }
        }
        return path.offsetBy(dx: rect.minX, dy: rect.minY)
    }

    private func bands(size: CGSize) -> [Band] {
        let column = min(max(position.column, 0), 6)
        let start = column - max(position.back + before, 0)
        let end = column + 1 + max(position.forward + after, 0)
        let firstRow = Int((start / 7).rounded(.down))
        let lastRow = Int((end / 7).rounded(.up)) - 1

        return (firstRow...max(firstRow, lastRow)).compactMap { row in
            let base = Double(row) * 7
            var left = max(start - base, 0)
            var right = min(end - base, 7)
            var top = position.row + Double(row)
            var bottom = top + 1
            // A week just being reached rises out of the one beside it, a
            // square wide, and then spreads along its row.
            let covered = right - left
            if row != 0, covered < 1 {
                let shown = min(max((covered - 0.08) / 0.92, 0), 1)
                guard shown > 0.02 else { return nil }
                if row < 0 {
                    left = right - 1
                    top = bottom - shown
                } else {
                    right = left + 1
                    bottom = top + shown
                }
            }
            return Band(row: row, left: left * size.width, right: right * size.width,
                        top: top * size.height, bottom: bottom * size.height)
        }
    }

    /// Traces the bands clockwise as one outline, inset, with every corner
    /// rounded, inner ones too.
    private func addOutline(of bands: [Band], to path: inout Path) {
        guard let first = bands.first, let last = bands.last else { return }
        var corners = [CGPoint(x: first.left, y: first.top), CGPoint(x: first.right, y: first.top)]
        for (upper, lower) in zip(bands, bands.dropFirst()) where abs(upper.right - lower.right) > 0.5 {
            corners += [CGPoint(x: upper.right, y: lower.top), CGPoint(x: lower.right, y: lower.top)]
        }
        corners += [CGPoint(x: last.right, y: last.bottom), CGPoint(x: last.left, y: last.bottom)]
        for (upper, lower) in zip(bands, bands.dropFirst()).reversed() where abs(upper.left - lower.left) > 0.5 {
            corners += [CGPoint(x: lower.left, y: lower.top), CGPoint(x: upper.left, y: lower.top)]
        }

        let count = corners.count
        /// The inward normal of the edge leaving corner `index`.
        func inward(_ index: Int) -> CGVector {
            let from = corners[index % count], to = corners[(index + 1) % count]
            let dx = to.x - from.x, dy = to.y - from.y
            return abs(dx) > abs(dy) ? CGVector(dx: 0, dy: dx > 0 ? 1 : -1) : CGVector(dx: dy > 0 ? -1 : 1, dy: 0)
        }
        let shortest = bands.map { min($0.right - $0.left, $0.bottom - $0.top) }.min() ?? 0
        let inset = min(inset, max(shortest, 0) / 3)
        let points = corners.indices.map { index in
            let a = inward(index + count - 1), b = inward(index)
            return CGPoint(x: corners[index].x + (a.dx + b.dx) * inset, y: corners[index].y + (a.dy + b.dy) * inset)
        }
        func length(_ index: Int) -> CGFloat {
            let from = points[index % count], to = points[(index + 1) % count]
            return abs(to.x - from.x) + abs(to.y - from.y)
        }
        path.move(to: CGPoint(x: (points[0].x + points[count - 1].x) / 2, y: (points[0].y + points[count - 1].y) / 2))
        for index in points.indices {
            path.addArc(tangent1End: points[index], tangent2End: points[(index + 1) % count],
                        radius: min(radius, length(index + count - 1) / 2, length(index) / 2))
        }
        path.closeSubpath()
    }
}

/// The plan drawn over the month: the days off in yellow, the days of leave
/// over them, and the dates again in colours that read on each, cut to its
/// shape so they change as the edge passes over them.
struct LeaveOverlay<Labels: View>: View, Animatable {
    var position: LeavePosition
    var off: DaysOff
    let before: Int
    let after: Int
    /// False where only the days off around the leave are to be drawn.
    let hasPicked: Bool
    let weeks: Int
    let isLifted: Bool
    let reduceMotion: Bool
    let labels: (Color) -> Labels

    /// The yellow grows out of the picked days when a plan appears.
    @State private var shownBefore = 0.0
    @State private var shownAfter = 0.0

    var animatableData: AnimatablePair<LeavePosition.Vector, DaysOff> {
        get { .init(position.vector, off) }
        set { (position.vector, off) = (newValue.first, newValue.second) }
    }

    var body: some View {
        let dayOff = LeaveShape(position: position, before: shownBefore, after: shownAfter, weeks: weeks, inset: 1.5, radius: 15)
        let picked = LeavePills(shape: LeaveShape(position: position, weeks: weeks, inset: 4, radius: 13), off: off)
        ZStack {
            dayOff.fill(LeaveMotion.dayOff)
            labels(.black).mask(dayOff)
            if hasPicked {
                picked.fill(LeaveMotion.picked)
                    .shadow(color: .black.opacity(isLifted ? 0.4 : 0.25), radius: isLifted ? 9 : 4, y: isLifted ? 6 : 2)
                labels(LeaveMotion.onPicked).mask(picked)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { reach(before, after) }
        .onChange(of: [before, after]) { reach($0[0], $0[1]) }
    }

    private func reach(_ before: Int, _ after: Int) {
        withAnimation(reduceMotion ? nil : LeaveMotion.reach) {
            shownBefore = Double(before)
            shownAfter = Double(after)
        }
    }
}

extension View {
    /// Moves with its parent as a unit, so views inside with animations of
    /// their own don't drift apart when a month with more weeks shifts it.
    @ViewBuilder
    func movesAsOne() -> some View {
        if #available(macOS 14.0, *) {
            geometryGroup()
        } else {
            transformEffect(.identity)
        }
    }
}

/// Words that roll over one after another when they change; words that stay
/// the same stay still.
struct RollingText: View {
    let words: [String]
    var spacing: CGFloat = 5
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: spacing) {
            ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                ZStack(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
                    Text(word)
                        .fixedSize()
                        .padding(.vertical, 5)  // room for Khmer marks and subscripts
                        .id(word)
                        .transition(reduceMotion ? .opacity : .asymmetric(
                            insertion: .move(edge: .bottom).combined(with: .opacity),
                            removal: .move(edge: .top).combined(with: .opacity)
                        ))
                }
                .clipped()
                .padding(.vertical, -2)
                .animation(.spring(response: 0.4, dampingFraction: 0.82).delay(reduceMotion ? 0 : Double(index) * 0.035), value: word)
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words.joined(separator: " "))
    }
}

/// "9 days off", when, and what it costs.
struct LeaveSummaryBar: View {
    let plan: LeavePlan
    let reasons: [LeaveReason]
    let onCopy: (String) -> Void
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                RollingText(words: headline)
                    .font(.app(size: 20, weight: .bold))
                RollingText(words: [detail])
                    .font(.app(size: 11.5))
                    .foregroundStyle(.secondary)
                Text(reasons.sumText.keepingTotal)
                    .font(.app(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .lineSpacing(1)
                    .minimumScaleFactor(0.75)
                    .help(reasons.sumText)
            }
            // All the room there is: beside a spacer it would only be offered half.
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                onCopy("\(headline.joined(separator: " ")): \(detail) (\(reasons.sumText))")
            } label: {
                Text(localized(km: "ចម្លង", en: "Copy"))
                    .font(.app(size: 12, weight: .semibold))
                    .foregroundStyle(LeaveMotion.onPicked)
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(LeaveMotion.picked))
            }
            .buttonStyle(.plain)
            .help(localized(km: "ចម្លងសេចក្ដីសង្ខេបនៃច្បាប់", en: "Copy the leave summary"))
            Button(action: onClear) {
                Image(systemName: "xmark")
                    .font(.app(size: 11, weight: .semibold))
                    .frame(width: 22, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help(localized(km: "សម្អាត (Esc)", en: "Clear (Esc)"))
            .accessibilityLabel(localized(km: "សម្អាត", en: "Clear"))
        }
    }

    private var headline: [String] {
        AppLanguage.current == .khmer
            ? ["ឈប់បាន", KhmerDateText.digits(String(plan.total)), "ថ្ងៃ"]
            : [String(plan.total), plan.total == 1 ? "day" : "days", "off"]
    }

    private var detail: String { "\(plan.datesText), \(plan.costText)" }
}

extension LeavePlan {
    /// "Dec 26 to Jan 3"
    var datesText: String {
        start == end ? name(start) : localized(km: "\(name(start)) ដល់ \(name(end))", en: "\(name(start)) to \(name(end))")
    }

    /// "for 3 leave days"
    var costText: String {
        leaveDays == 0
            ? localized(km: "មិនបាច់សុំច្បាប់", en: "no leave needed")
            : localized(km: "សុំច្បាប់ \(KhmerDateText.digits(String(leaveDays))) ថ្ងៃ",
                        en: "for \(leaveDays) leave \(leaveDays == 1 ? "day" : "days")")
    }

    private func name(_ day: CalendarDay) -> String {
        localized(km: "\(KhmerDateText.digits(String(day.day))) \(KhmerDateText.months[day.month - 1])",
                  en: "\(KhmerMonth.englishMonth(day.month).prefix(3)) \(day.day)")
    }
}

extension LeaveReason {
    /// "Weekend", "Pchum Ben"
    var name: String {
        switch kind {
        case .leave: localized(km: "សុំច្បាប់", en: "Leave")
        case .weekend: localized(km: "ចុងសប្ដាហ៍", en: "Weekend")
        case .holiday(let holiday):
            // Without its (Day 1).
            localized(km: holiday.khmerName, en: holiday.name).replacingOccurrences(of: #" \([^)]*\)$"#, with: "", options: .regularExpression)
        }
    }

    /// "Sat 26 – Sun 27"
    var daysText: String {
        first == last ? Self.text(first) : "\(Self.text(first)) – \(Self.text(last))"
    }

    private static let englishWeekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    private static func text(_ day: CalendarDay) -> String {
        let weekday = KhmerDateText.calendar.component(.weekday, from: day.date()) - 1
        return localized(km: "\(KhmerMonth.weekdayNames[weekday]) \(KhmerDateText.digits(String(day.day)))",
                         en: "\(englishWeekdays[weekday]) \(day.day)")
    }

    var color: Color {
        switch kind {
        case .leave: LeaveMotion.picked
        case .weekend: LeaveMotion.dayOff
        case .holiday: .red
        }
    }

    /// Leave first, then weekends, then holidays.
    fileprivate var rank: Int {
        switch kind {
        case .leave: 0
        case .weekend: 1
        case .holiday: 2
        }
    }
}

extension [LeaveReason] {
    /// What the break adds up to: "3 leave + 4 weekend + 3 Pchum Ben = 10".
    var sumText: String {
        var sums: [LeaveReason] = []
        for reason in self {
            if let index = sums.firstIndex(where: { $0.kind.isSame(as: reason.kind) }) {
                sums[index].count += reason.count
            } else {
                sums.append(reason)
            }
        }
        let parts = sums.sorted { ($0.rank, $0.first) < ($1.rank, $1.first) }.map { sum in
            localized(km: "\(sum.name) \(KhmerDateText.digits(String(sum.count)))",
                      en: "\(sum.count) \(sum.rank == 2 ? sum.name : sum.name.lowercased())")
        }
        let total = String(reduce(0) { $0 + $1.count })
        return "\(parts.joined(separator: " + ")) = \(localized(km: KhmerDateText.digits(total), en: total))"
    }
}

private extension String {
    /// With its "= 10" kept on the line of the last number.
    var keepingTotal: String { replacingOccurrences(of: " = ", with: "\u{A0}=\u{A0}") }
}

/// The breaks ahead worth taking leave for, month by month. Clicking one
/// shows it on the grid, and why it is that long.
struct LeaveSuggestionList: View {
    @ObservedObject var model: CalendarModel
    let onPick: (LeavePlan) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var highlight

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                Text(localized(km: "ថ្ងៃល្អសម្រាប់សុំច្បាប់", en: "Best days to take leave"))
                    .font(.app(size: 13, weight: .semibold))
                Text(localized(km: "ចង់សុំច្បាប់ប៉ុន្មានថ្ងៃ?", en: "How many days of leave do you want?"))
                    .font(.app(size: 11))
                    .foregroundStyle(.secondary)
                countPicker
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6, pinnedViews: .sectionHeaders) {
                    if model.suggestions.isEmpty {
                        Text(localized(km: "រកមិនឃើញថ្ងៃឈប់សម្រាកវែងជាងធម្មតាទេ។", en: "No holidays make these days go further in the coming year."))
                            .font(.app(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    ForEach(model.suggestions) { month in
                        Section {
                            ForEach(month.suggestions) { suggestion in
                                Button { onPick(suggestion.plan) } label: {
                                    LeaveSuggestionRow(suggestion: suggestion, isShown: isShown(suggestion.plan))
                                }
                                .buttonStyle(.plain)
                            }
                        } header: {
                            Text(localized(km: "\(KhmerDateText.months[month.month - 1]) \(KhmerDateText.digits(String(month.year)))",
                                           en: "\(KhmerMonth.englishMonth(month.month)) \(String(month.year))"))
                                .font(.app(size: 12, weight: .bold))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 4)
                                .background(Color(nsColor: .windowBackgroundColor))
                                .accessibilityAddTraits(.isHeader)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .animation(reduceMotion ? nil : LeaveMotion.glide, value: model.leave)
    }

    private var countPicker: some View {
        HStack(spacing: 0) {
            ForEach([1, 2, 3, 4, 5, 6, 7, 10], id: \.self) { count in
                let isSelected = count == model.suggestedLeaveDays
                Button { model.suggestedLeaveDays = count } label: {
                    Text(localized(km: KhmerDateText.digits(String(count)), en: String(count)))
                        .font(.app(size: 12, weight: .semibold))
                        .foregroundStyle(isSelected ? LeaveMotion.onPicked : Color.primary)
                        .frame(maxWidth: .infinity, minHeight: 24)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(LeaveMotion.picked)
                                    .matchedGeometryEffect(id: "count", in: highlight)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.07)))
        .animation(reduceMotion ? nil : LeaveMotion.glide, value: model.suggestedLeaveDays)
    }

    private func isShown(_ plan: LeavePlan) -> Bool {
        model.leave?.first == plan.first && model.leave?.last == plan.last
    }
}

private struct LeaveSuggestionRow: View {
    let suggestion: LeaveSuggestion
    let isShown: Bool

    var body: some View {
        let plan = suggestion.plan
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(spacing: 0) {
                    Text(localized(km: KhmerDateText.digits(String(plan.total)), en: String(plan.total)))
                        .font(.app(size: 18, weight: .bold, design: .rounded))
                    Text(localized(km: "ថ្ងៃ", en: "days"))
                        .font(.app(size: 9, weight: .medium))
                }
                .foregroundStyle(.black)
                .frame(width: 40, height: 42)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(LeaveMotion.dayOff))

                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.datesText)
                        .font(.app(size: 12, weight: .semibold))
                    Text(suggestion.reasons.sumText.keepingTotal)
                        .font(.app(size: 10.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if isShown {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(suggestion.reasons, id: \.first) { reason in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Circle().fill(reason.color).frame(width: 6, height: 6)
                            Text(reason.daysText)
                                .font(.app(size: 10.5, weight: .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .frame(width: 98, alignment: .leading)
                            Text(reason.name)
                                .font(.app(size: 10.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 2)
                .transition(.opacity)
            }
        }
        .padding(7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(isShown ? LeaveMotion.dayOff.opacity(0.16) : Color.primary.opacity(0.03)))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(isShown ? LeaveMotion.dayOff : Color.primary.opacity(0.12)))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isShown ? .isSelected : [])
    }
}
