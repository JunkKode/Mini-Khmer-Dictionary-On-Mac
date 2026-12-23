//
//  LeavePlan.swift
//  Mini Khmer Dictionary
//
//  Foundation only; tested by Tools/test_formula_engine.sh.
//

import Foundation

/// How long a break some days of leave really give: the days asked for plus
/// the weekends and public holidays that touch them.
nonisolated struct LeavePlan: Hashable, Sendable {
    /// The day the selection grew from; it stays put while the ends move.
    let anchor: CalendarDay
    /// The days picked, first to last.
    let first: CalendarDay
    let last: CalendarDay
    /// Days off already, right before `first` and right after `last`.
    let before: Int
    let after: Int
    /// Working days among those picked: what has to be asked for.
    let leaveDays: Int
    /// Every day off in a row, the picked ones included.
    let total: Int

    /// The whole break.
    var start: CalendarDay { first.adding(days: -before) }
    var end: CalendarDay { last.adding(days: after) }

    init(anchor: CalendarDay, to other: CalendarDay, google: [CalendarDay: [String]] = [:]) {
        self.init(anchor: anchor, first: min(anchor, other), last: max(anchor, other), google: google)
    }

    init(anchor: CalendarDay, first: CalendarDay, last: CalendarDay, google: [CalendarDay: [String]] = [:]) {
        self.anchor = anchor
        self.first = first
        self.last = last

        var picked = 0
        var working = 0
        var day = first
        while day <= last {
            picked += 1
            if !Self.isDayOff(day, google: google) { working += 1 }
            day = day.adding(days: 1)
        }
        func run(from start: CalendarDay, step: Int) -> Int {
            var count = 0
            var day = start.adding(days: step)
            while count < 60, Self.isDayOff(day, google: google) {
                count += 1
                day = day.adding(days: step)
            }
            return count
        }
        before = run(from: first, step: -1)
        after = run(from: last, step: 1)
        leaveDays = working
        total = before + picked + after
    }

    func contains(_ day: CalendarDay) -> Bool { day >= first && day <= last }

    /// The same number of days, moved.
    func moved(by days: Int, google: [CalendarDay: [String]] = [:]) -> LeavePlan {
        LeavePlan(anchor: anchor.adding(days: days), first: first.adding(days: days),
                  last: last.adding(days: days), google: google)
    }

    /// Saturday, Sunday or a public holiday: the days marked red. Observances
    /// such as Meak Bochea are working days.
    static func isDayOff(_ day: CalendarDay, google: [CalendarDay: [String]] = [:]) -> Bool {
        let weekday = KhmerDateText.calendar.component(.weekday, from: day.date())
        return weekday == 1 || weekday == 7
            || KhmerHolidays.holidays(on: day, google: google).contains(where: \.isPublic)
    }
}

/// Why some days of a break are off.
nonisolated struct LeaveReason: Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case leave
        case weekend
        case holiday(KhmerHoliday)
    }

    let kind: Kind
    let first: CalendarDay
    var last: CalendarDay
    var count: Int

    /// The break in order, neighbouring days off for the same reason taken
    /// together. A holiday on a weekend adds nothing, so it counts as weekend.
    static func reasons(for plan: LeavePlan, google: [CalendarDay: [String]] = [:]) -> [LeaveReason] {
        var reasons: [LeaveReason] = []
        for offset in 0..<plan.total {
            let day = plan.start.adding(days: offset)
            let weekday = KhmerDateText.calendar.component(.weekday, from: day.date())
            let kind: Kind = if weekday == 1 || weekday == 7 {
                .weekend
            } else if let holiday = KhmerHolidays.holidays(on: day, google: google).first(where: \.isPublic) {
                .holiday(holiday)
            } else {
                .leave
            }
            if let previous = reasons.last, previous.kind.isSame(as: kind) {
                reasons[reasons.count - 1].last = day
                reasons[reasons.count - 1].count += 1
            } else {
                reasons.append(LeaveReason(kind: kind, first: day, last: day, count: 1))
            }
        }
        return reasons
    }
}

extension LeaveReason.Kind {
    /// The days of one festival are one reason, whatever each is called.
    nonisolated func isSame(as other: Self) -> Bool {
        switch (self, other) {
        case (.leave, .leave), (.weekend, .weekend): true
        case (.holiday(let mine), .holiday(let theirs)): mine.key == theirs.key
        default: false
        }
    }
}

/// The leave worth asking for: where a few days join holidays and weekends
/// into long breaks.
nonisolated enum LeaveSuggestions {
    /// Breaks for exactly `leaveDays` of leave, starting from `day` on and
    /// within `horizon` days, soonest first. Each beats what the same leave
    /// gives without holidays; where some overlap, the longest is kept.
    static func best(for leaveDays: Int, from day: CalendarDay, horizon: Int = 365,
                     google: [CalendarDay: [String]] = [:]) -> [LeavePlan] {
        guard leaveDays > 0 else { return [] }
        let working = (0..<horizon).map { day.adding(days: $0) }.filter { !LeavePlan.isDayOff($0, google: google) }

        guard working.count >= leaveDays else { return [] }
        let ordinary = leaveDays + 2 * (leaveDays / 5 + 1)
        let candidates = (0...(working.count - leaveDays))
            .map { LeavePlan(anchor: working[$0], to: working[$0 + leaveDays - 1], google: google) }
            .filter { $0.total > ordinary && $0.start >= day }
            .sorted { ($1.total, $0.start) < ($0.total, $1.start) }

        var chosen: [LeavePlan] = []
        for plan in candidates where !chosen.contains(where: { $0.start <= plan.end && plan.start <= $0.end }) {
            chosen.append(plan)
        }
        return chosen.sorted { $0.start < $1.start }
    }
}

extension CalendarDay {
    /// Days from this one to `other`.
    nonisolated func days(to other: CalendarDay) -> Int {
        KhmerDateText.calendar.dateComponents([.day], from: date(), to: other.date()).day ?? 0
    }
}
