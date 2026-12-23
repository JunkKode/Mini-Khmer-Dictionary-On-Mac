//
//  CalendarModel.swift
//  Mini Khmer Dictionary
//

import AppKit
import Combine

/// The day weeks start on in the Calendar: Monday unless chosen otherwise.
enum WeekStart: Int, CaseIterable, Identifiable {
    /// Numbered as in `Calendar`.
    case monday = 2
    case sunday = 1
    
    static let storageKey = "calendarWeekStart"
    static let didChange = Notification.Name("CalendarWeekStartDidChange")
    
    var id: Int { rawValue }
    
    var title: String {
        switch self {
            case .monday: localized(km: "ច័ន្ទ", en: "Monday")
            case .sunday: localized(km: "អាទិត្យ", en: "Sunday")
        }
    }
    
    static var current: WeekStart {
        WeekStart(rawValue: UserDefaults.standard.integer(forKey: storageKey)) ?? .monday
    }
    
    static func choose(_ start: WeekStart) {
        UserDefaults.standard.set(start.rawValue, forKey: storageKey)
        NotificationCenter.default.post(name: didChange, object: nil)
    }
}

/// A break worth asking for, and why it is that long.
struct LeaveSuggestion: Identifiable, Equatable {
    let plan: LeavePlan
    let reasons: [LeaveReason]
    var id: CalendarDay { plan.first }
}

/// The suggestions whose leave starts in one month.
struct LeaveSuggestionMonth: Identifiable, Equatable {
    let year: Int
    let month: Int
    var suggestions: [LeaveSuggestion]
    var id: Int { year * 12 + month }
}

/// A place in the calendar to scroll to.
struct CalendarReveal: Equatable {
    /// Tells two requests for the same place apart.
    let id: Int
    let first: CalendarDay
    let last: CalendarDay
    /// Whether to bring the month to the top, or only the days into view.
    let wholeMonth: Bool
    var glides = true
}

/// One month laid out.
struct CalendarPage: Identifiable, Equatable {
    var id: Int { year * 12 + month - 1 }
    let year: Int
    let month: Int
    let days: [KhmerMonthDay]
    let lunarMonths: String
    let lunarYear: String
}

/// The Calendar tab: which month is showing, the day picked, and Google's
/// Cambodian holiday list kept up to date in the background.
@MainActor
final class CalendarModel: ObservableObject {
    @Published private(set) var month: (year: Int, month: Int) {
        didSet { if month != oldValue { layOutPage() } }
    }
    @Published var selected: CalendarDay
    /// Google's public holidays by day, from the cached calendar file.
    @Published private(set) var google: [CalendarDay: [String]] = [:] {
        didSet {
            rebuildMonth()
            if let leave { self.leave = leave.moved(by: 0, google: google) }
            if isSuggesting { findSuggestions() }
        }
    }
    /// The days of leave being planned on the grid, and the break they give.
    @Published private(set) var leave: LeavePlan? {
        didSet { if leave != oldValue { leaveReasons = leave.map { LeaveReason.reasons(for: $0, google: google) } ?? [] } }
    }
    /// Why each part of that break is off.
    @Published private(set) var leaveReasons: [LeaveReason] = []
    @Published private(set) var weekStart = WeekStart.current
    /// The month showing, laid out.
    @Published private(set) var page: CalendarPage?
    /// Where the list of months was last asked to go.
    @Published private(set) var reveal: CalendarReveal
    /// Months laid out so far, by number.
    private var laidOut: [Int: [KhmerMonthDay]] = [:]
    /// Whether the best leave picks are listed in place of the events.
    @Published private(set) var isSuggesting = false
    @Published private(set) var suggestions: [LeaveSuggestionMonth] = []
    /// Whether the months and years are dropped down from the title.
    @Published private(set) var isPickingMonth = false
    /// How many days of leave to look for.
    @Published var suggestedLeaveDays = 3 {
        didSet { if suggestedLeaveDays != oldValue { findSuggestions() } }
    }
    @Published private(set) var lastSync: Date?
    @Published private(set) var isSyncing = false
    @Published private(set) var syncError: String?
    
    /// Google's public "Holidays in Cambodia" calendar. Read-only, no
    /// account needed; nothing about the user is sent.
    static let feedURL = URL(string: "https://calendar.google.com/calendar/ical/en.kh%23holiday%40group.v.calendar.google.com/public/basic.ics")!
    /// Refresh at most this often; holidays are announced months ahead.
    private static let refreshInterval: TimeInterval = 7 * 86_400
    
    init() {
        let today = CalendarDay(Date())
        month = (today.year, today.month)
        selected = today
        reveal = CalendarReveal(id: 0, first: today, last: today, wholeMonth: true, glides: false)
        loadCache()
        rebuildMonth()
        NotificationCenter.default.addObserver(forName: WeekStart.didChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.weekStart = .current
                self?.rebuildMonth()
            }
        }
    }
    
    /// The showing month's number, as `CalendarDay.monthNumber`.
    var monthNumber: Int { month.year * 12 + month.month - 1 }
    
    /// A month's weeks, padded to whole ones.
    func days(inMonth number: Int) -> [KhmerMonthDay] {
        if let days = laidOut[number] { return days }
        let days = KhmerMonth.days(year: number / 12, month: number % 12 + 1, google: google, firstWeekday: weekStart.rawValue)
        laidOut[number] = days
        return days
    }
    
    /// The list was scrolled to a month: it is the one showing, but the day
    /// picked stays.
    func scrolled(to number: Int) {
        if number != monthNumber { month = (number / 12, number % 12 + 1) }
    }
    
    private func goTo(_ first: CalendarDay, _ last: CalendarDay? = nil, wholeMonth: Bool = false) {
        reveal = CalendarReveal(id: reveal.id + 1, first: first, last: last ?? first, wholeMonth: wholeMonth)
    }
    
    private func rebuildMonth() {
        laidOut = [:]
        layOutPage()
    }
    
    private func layOutPage() {
        let span = KhmerMonth.lunarSpan(year: month.year, month: month.month)
        page = CalendarPage(year: month.year, month: month.month, days: days(inMonth: monthNumber),
                            lunarMonths: span.months, lunarYear: span.year)
    }
    
    private static func month(_ offset: Int, from month: (year: Int, month: Int)) -> (year: Int, month: Int) {
        let index = month.year * 12 + month.month - 1 + offset
        return (index / 12, index % 12 + 1)
    }
    
    var today: CalendarDay { CalendarDay(Date()) }
    
    func holidays(on day: CalendarDay) -> [KhmerHoliday] {
        KhmerHolidays.holidays(on: day, google: google)
    }
    
    /// Whether Google's list covers the showing year.
    var googleCoversMonth: Bool {
        google.keys.contains { $0.year == month.year }
    }
    
    // MARK: - Moving
    
    func showMonth(offset: Int) {
        let moved = Self.month(offset, from: month)
        goToMonth(year: moved.year, month: moved.month)
    }
    
    func goToMonth(year: Int, month number: Int) {
        let first = CalendarDay(year: year, month: number, day: 1)
        month = (year, number)
        // Keep the same day of the month selected where it exists.
        let days = KhmerDateText.calendar.range(of: .day, in: .month, for: first.date())?.count ?? 28
        selected = CalendarDay(year: year, month: number, day: min(selected.day, days))
        goTo(first, wholeMonth: true)
    }
    
    func toggleMonthPicker() { isPickingMonth.toggle() }
    func closeMonthPicker() { isPickingMonth = false }
    
    func goToToday() {
        select(today)
        goTo(today, wholeMonth: true)
    }
    
    func select(_ day: CalendarDay) {
        leave = nil
        selected = day
        if (day.year, day.month) != (month.year, month.month) { month = (day.year, day.month) }
        goTo(day)
    }
    
    // MARK: - Planning leave
    
    /// Picks the days from `anchor` to `day`, whichever comes first.
    func planLeave(from anchor: CalendarDay, to day: CalendarDay) {
        if let leave, leave.anchor == anchor, leave.first == min(anchor, day), leave.last == max(anchor, day) { return }
        setLeave(LeavePlan(anchor: anchor, to: day, google: google))
    }
    
    /// Moves `plan`'s days, keeping how many there are.
    func moveLeave(_ plan: LeavePlan, by days: Int) {
        guard leave?.anchor != plan.anchor.adding(days: days) || leave?.first != plan.first.adding(days: days) else { return }
        setLeave(plan.moved(by: days, google: google))
    }
    
    private func setLeave(_ plan: LeavePlan) {
        if plan != leave { leave = plan }
    }
    
    /// Returns `false` when there was nothing to clear.
    @discardableResult
    func clearLeave() -> Bool {
        guard leave != nil else { return false }
        leave = nil
        return true
    }
    
    func toggleSuggestions() {
        isSuggesting.toggle()
        if isSuggesting { findSuggestions() }
    }
    
    /// Shows a suggestion on the grid, ready to be moved or copied.
    func show(_ plan: LeavePlan) {
        selected = plan.first
        if (plan.first.year, plan.first.month) != (month.year, month.month) { month = (plan.first.year, plan.first.month) }
        setLeave(plan)
        goTo(plan.start, plan.end)
    }
    
    private func findSuggestions() {
        var months: [LeaveSuggestionMonth] = []
        for plan in LeaveSuggestions.best(for: suggestedLeaveDays, from: today, google: google) {
            let suggestion = LeaveSuggestion(plan: plan, reasons: LeaveReason.reasons(for: plan, google: google))
            if let last = months.last, (last.year, last.month) == (plan.first.year, plan.first.month) {
                months[months.count - 1].suggestions.append(suggestion)
            } else {
                months.append(LeaveSuggestionMonth(year: plan.first.year, month: plan.first.month, suggestions: [suggestion]))
            }
        }
        suggestions = months
    }
    
    /// Escape: closes the month picker, clears the plan, then puts the
    /// suggestions away. Returns `false` when there was none of them.
    func handleEscape() -> Bool {
        if isPickingMonth { closeMonthPicker(); return true }
        if clearLeave() { return true }
        guard isSuggesting else { return false }
        isSuggesting = false
        return true
    }
    
    /// Shift and an arrow: moves the end of the plan away from its anchor,
    /// starting one from the selected day.
    private func extendLeave(by days: Int) {
        let anchor = leave?.anchor ?? selected
        let head = leave.map { $0.anchor == $0.first ? $0.last : $0.first } ?? selected
        let target = head.adding(days: days)
        planLeave(from: anchor, to: target)
        selected = target  // not select(), which clears the plan
        if (target.year, target.month) != (month.year, month.month) { month = (target.year, target.month) }
        goTo(target)
    }
    
    /// Arrow keys move the selection, with Shift they pick days of leave;
    /// Page Up/Down or ⌘ and an arrow change month, ⌥⌘ and an arrow the year.
    func handleKeyDown(_ event: NSEvent) -> Bool {
        // ⌘L lists the best leave picks.
        if event.keyCode == 37, event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command {
            toggleSuggestions()
            return true
        }
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if let step = [123: -1, 126: -1, 124: 1, 125: 1][Int(event.keyCode)] {
            if modifiers == .command { showMonth(offset: step); return true }
            if modifiers == [.command, .option] { showMonth(offset: step * 12); return true }
        }
        if event.keyCode == 38, modifiers == .command {  // ⌘J
            toggleMonthPicker()
            return true
        }
        if event.keyCode == 17, modifiers == .command {  // ⌘T
            goToToday()
            return true
        }
        guard event.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return false }
        if event.modifierFlags.contains(.shift), let days = [123: -1, 124: 1, 125: 7, 126: -7][Int(event.keyCode)] {
            extendLeave(by: days)
            return true
        }
        switch event.keyCode {
            case 123: select(selected.adding(days: -1))
            case 124: select(selected.adding(days: 1))
            case 125: select(selected.adding(days: 7))
            case 126: select(selected.adding(days: -7))
            case 116: showMonth(offset: -1)  // page up
            case 121: showMonth(offset: 1)   // page down
            case 115: goToToday()            // home
            default: return false
        }
        return true
    }
    
    // MARK: - Google holidays
    
    private var cacheURL: URL? {
        guard let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        return support
            .appendingPathComponent("Mini Khmer Dictionary", isDirectory: true)
            .appendingPathComponent("Holidays", isDirectory: true)
            .appendingPathComponent("google-kh.ics")
    }
    
    private func loadCache() {
        guard let url = cacheURL, let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        google = ICalendarReader.allDayEvents(in: text)
        lastSync = (try? FileManager.default.attributesOfItem(atPath: url.path)[.modificationDate]) as? Date
    }
    
    /// Fetches Google's list if the copy on disk is missing or a week old.
    func refreshIfNeeded() async {
        if let lastSync, Date().timeIntervalSince(lastSync) < Self.refreshInterval { return }
        await sync()
    }
    
    func sync() async {
        guard !isSyncing else { return }
        isSyncing = true
        syncError = nil
        defer { isSyncing = false }
        do {
            let (data, response) = try await URLSession.shared.data(from: Self.feedURL)
            guard (response as? HTTPURLResponse)?.statusCode == 200, let text = String(data: data, encoding: .utf8) else {
                throw URLError(.badServerResponse)
            }
            let events = ICalendarReader.allDayEvents(in: text)
            guard !events.isEmpty else { throw URLError(.cannotParseResponse) }
            google = events
            lastSync = Date()
            if let url = cacheURL {
                try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? text.write(to: url, atomically: true, encoding: .utf8)
            }
        } catch {
            syncError = localized(
                km: "មិនអាចភ្ជាប់ទៅ Google Calendar បានទេ។ កំពុងបង្ហាញថ្ងៃឈប់សម្រាកដែលគណនា\(google.isEmpty ? "" : " និងទិន្នន័យដែលបានធ្វើសមកាលកម្មចុងក្រោយ")។",
                en: "Couldn't reach Google Calendar. Showing calculated holidays\(google.isEmpty ? "" : " and the last copy synced")."
            )
        }
    }
}
