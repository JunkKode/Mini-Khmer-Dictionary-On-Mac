//
//  CalendarView.swift
//  Mini Khmer Dictionary
//

import AppKit
import SwiftUI

/// A month in both calendars, laid out like a printed Khmer calendar: the
/// solar date with its lunar day under it, holy days marked with a monk,
/// holidays in red and observances in blue, and every event of the month
/// listed underneath.
struct CalendarView: View {
    @ObservedObject var model: CalendarModel
    let onCopy: (String) -> Void
    var isStandalone = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var timeline: MonthTimeline
    /// The month whose events are listed: the one showing, once scrolling
    /// has paused on it.
    @State private var listed: CalendarPage?

    init(model: CalendarModel, onCopy: @escaping (String) -> Void, isStandalone: Bool = false) {
        self.model = model
        self.onCopy = onCopy
        self.isStandalone = isStandalone
        _timeline = State(wrappedValue: MonthTimeline(rowHeight: isStandalone ? 62 : 52))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: 0) {
                    monthTable
                        .padding(.horizontal, 12)
                        .padding(.top, 10)
                        .padding(.bottom, 8)
                    bottomBar
                    if !isStandalone {
                        Spacer(minLength: 0)
                    }
                }
                .frame(
                    minWidth: 380,
                    maxWidth: isStandalone ? .infinity : 380,
                    maxHeight: isStandalone ? .infinity : nil
                )

                Divider()

                ZStack {
                    if model.isSuggesting {
                        LeaveSuggestionList(model: model) { plan in
                            withAnimation(springy) { model.show(plan) }
                        }
                        .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
                    } else {
                        if let page = listed ?? model.page {
                            eventList(page)
                                .id(page.id)
                                .transition(.opacity)
                        }
                    }
                }
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: listed?.id)
                    .clipped()
                    .animation(reduceMotion ? nil : LeaveMotion.glide, value: model.isSuggesting)
                    .frame(
                        minWidth: isStandalone ? 270 : nil,
                        maxWidth: isStandalone ? 360 : .infinity,
                        maxHeight: .infinity
                    )
            }
        }
        .overlay(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                if model.isPickingMonth {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { model.closeMonthPicker() }
                        .accessibilityHidden(true)
                    MonthPicker(model: model)
                        .padding(.leading, 10)
                        .padding(.top, 58)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.9, anchor: .topLeading).combined(with: .opacity))
                }
            }
            .animation(springy, value: model.isPickingMonth)
        }
        .onDisappear { model.closeMonthPicker() }
        .task { await model.refreshIfNeeded() }
        .task(id: model.page) {
            if listed != nil { try? await Task.sleep(nanoseconds: 150_000_000) }
            if !Task.isCancelled { listed = model.page }
        }
    }

    private var springy: Animation? {
        reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.86)
    }

    private var khmerTitle: String {
        "\(KhmerDateText.months[model.month.month - 1]) \(KhmerDateText.digits(String(model.month.year)))"
    }

    private var englishTitle: String {
        "\(KhmerMonth.englishMonth(model.month.month)) \(String(model.month.year))"
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            HStack(spacing: 10) {
                Button { model.toggleMonthPicker() } label: {
                    VStack(alignment: .leading, spacing: -3) {
                        MorphingTitle(text: localized(km: khmerTitle, en: englishTitle), order: model.monthNumber,
                                      size: 20, showsChevron: true, height: 36)
                        MorphingTitle(text: localized(km: englishTitle, en: khmerTitle), order: model.monthNumber,
                                      size: 11.5, weight: .semibold, color: .secondary, height: 21)
                    }
                    .frame(width: 188, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(localized(km: "ជ្រើសរើសខែ ឬឆ្នាំ (⌘J)", en: "Choose a month or year (⌘J)"))
                .accessibilityLabel(localized(km: khmerTitle, en: englishTitle))

                Spacer(minLength: 0)

                Button(appTitle: localized(km: "ថ្ងៃនេះ", en: "Today"), size: 11) {
                    withAnimation(springy) { model.goToToday() }
                }
                .controlSize(.small)
                .disabled(model.selected == model.today && model.monthNumber == model.today.monthNumber)
                .help(localized(km: "ទៅកាន់ថ្ងៃនេះ (⌘T)", en: "Go to today (⌘T)"))

                Button { model.toggleSuggestions() } label: {
                    Image(systemName: model.isSuggesting ? "lightbulb.fill" : "lightbulb")
                        .foregroundStyle(model.isSuggesting ? LeaveMotion.dayOff : Color.secondary)
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.borderless)
                .help(localized(km: "ណែនាំថ្ងៃសុំច្បាប់ល្អបំផុត (⌘L)", en: "Best days to take leave (⌘L)"))
                .accessibilityLabel(localized(km: "ណែនាំថ្ងៃសុំច្បាប់ល្អបំផុត", en: "Best days to take leave"))
            }
            // As wide as the months under it.
            .frame(width: 354)

            // The lunar months and year, turning over with the title.
            VStack(spacing: -4) {
                MorphingTitle(text: model.page?.lunarMonths ?? "", order: model.monthNumber,
                              size: 13, weight: .medium, isTrailing: true, height: 26)
                MorphingTitle(text: model.page?.lunarYear ?? "", order: model.monthNumber,
                              size: 12, weight: .regular, color: .secondary, isTrailing: true, height: 23)
            }
            .frame(maxWidth: .infinity)

            syncButton
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 3)
    }

    private var syncButton: some View {
        Button {
            Task { await model.sync() }
        } label: {
            Group {
                if model.isSyncing {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: model.syncError != nil ? "exclamationmark.icloud" : model.google.isEmpty ? "icloud.and.arrow.down" : "checkmark.icloud")
                        .foregroundStyle(model.syncError != nil ? Color.orange : Color.secondary)
                }
            }
            .frame(width: 20, height: 20)
        }
        .buttonStyle(.borderless)
        .help(syncHelp)
    }

    private var syncHelp: String {
        if let error = model.syncError { return error }
        guard let last = model.lastSync else {
            return localized(km: "ទាញយកថ្ងៃឈប់សម្រាកផ្លូវការរបស់កម្ពុជាពី Google Calendar ដើម្បីផ្ទៀងផ្ទាត់", en: "Fetch Cambodia's official public holidays from Google Calendar to check the calculated ones")
        }
        let dateText = last.formatted(date: .abbreviated, time: .shortened)
        return localized(km: "បានផ្ទៀងផ្ទាត់ថ្ងៃឈប់សម្រាកជាមួយ Google Calendar នៅ \(dateText)។ ចុចដើម្បីធ្វើសមកាលកម្មឥឡូវ។", en: "Holidays checked against Google Calendar, synced \(dateText). Click to sync now.")
    }

    // MARK: - Grid

    private var monthTable: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Array(KhmerMonth.weekdayOrder(from: model.weekStart.rawValue).enumerated()), id: \.element) { index, weekday in
                    Text(KhmerMonth.weekdayNames[weekday])
                        .font(.app(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .overlay(alignment: .trailing) { if index < 6 { separator(vertical: true) } }
                }
            }
            .background(Color.primary.opacity(0.05))
            .contextMenu {
                Picker(localized(km: "សប្ដាហ៍ចាប់ផ្ដើមថ្ងៃ", en: "Week starts on"), selection: Binding(
                    get: { model.weekStart },
                    set: { WeekStart.choose($0) }
                )) {
                    ForEach(WeekStart.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.inline)
            }
            .help(localized(km: "ចុចស្ដាំដើម្បីជ្រើសថ្ងៃដំបូងនៃសប្ដាហ៍", en: "Right-click to choose the first day of the week"))
            separator(vertical: false)

            MonthList(model: model, timeline: timeline)
                // A month's name (34), six rows of 52 and a little air, so any
                // month shows whole.
                .frame(minHeight: 352, maxHeight: isStandalone ? .infinity : 352)
        }
        .background(Color.primary.opacity(0.025))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
    }

    private func separator(vertical: Bool) -> some View {
        Rectangle()
            .fill(Color.primary.opacity(0.09))
            .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
    }

    private func clearLeave() {
        withAnimation(springy) { _ = model.clearLeave() }
    }

    // MARK: - Selected day

    /// The picked day, or the leave being planned. The same height either
    /// way, so the grid above never moves.
    private var bottomBar: some View {
        ZStack {
            if let plan = model.leave {
                LeaveSummaryBar(plan: plan, reasons: model.leaveReasons, onCopy: onCopy, onClear: clearLeave)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            } else {
                selectedDayBar
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        // Khmer marks reach above the line: room for them before the cut.
        .padding(.top, 5)
        .frame(height: 86, alignment: .top)
        .clipped()
        .animation(reduceMotion ? nil : LeaveMotion.glide, value: model.leave == nil)
        .movesAsOne()
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
    }

    private var selectedDayBar: some View {
        let date = model.selected.date()
        return HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                // The lunar date, then the solar one, each with its own line
                // so their words keep their places from day to day.
                let order = Int((date.timeIntervalSinceReferenceDate / 86_400).rounded())
                if let lunar = KhmerLunarCalendar.date(for: date) {
                    MorphingTitle(text: "ថ្ងៃ \(lunar.fullText)", order: order, size: 12, weight: .medium, byWord: true, height: 23)
                    MorphingTitle(text: "ត្រូវនឹង \(KhmerDateText.solar(date))", order: order, size: 12, weight: .medium, byWord: true, height: 23)
                } else {
                    MorphingTitle(text: KhmerDateText.solar(date), order: order, size: 12, weight: .medium, byWord: true, height: 23)
                }
                Text(localized(km: "អូសលើថ្ងៃដើម្បីគណនាថ្ងៃឈប់សម្រាក", en: "Drag across days to plan leave"))
                    .font(.app(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.top, 3)
            }
            Spacer(minLength: 4)
            Button {
                onCopy(KhmerDateText.lunarAndSolar(date) ?? KhmerDateText.solar(date))
            } label: {
                Image(systemName: "doc.on.doc").font(.app(size: 11))
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help(localized(km: "ចម្លងកាលបរិច្ឆេទទាំងពីរប្រតិទិន", en: "Copy the date in both calendars"))
        }
    }

    // MARK: - Events

    private func eventList(_ page: CalendarPage) -> some View {
        let events = KhmerMonth.events(in: page.days)
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Text(localized(km: "ព្រឹត្តិការណ៍", en: "Events"))
                            .font(.app(size: 13, weight: .semibold))
                        Text(localized(km: "ខែ\(KhmerDateText.months[page.month - 1])", en: "in \(KhmerMonth.englishMonth(page.month))"))
                            .font(.app(size: 11))
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        if !events.isEmpty {
                            Text("\(events.reduce(0) { $0 + $1.holidays.count })")
                                .font(.app(size: 10, weight: .semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.primary.opacity(0.08)))
                        }
                    }
                    .padding(.bottom, 2)
                    if events.isEmpty {
                        Text(localized(km: "គ្មានថ្ងៃឈប់សម្រាក ឬថ្ងៃប្រារព្ធពិធីក្នុងខែនេះទេ។", en: "No holidays or observances this month."))
                            .font(.app(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(.top, 6)
                    }
                    ForEach(events) { square in
                        EventDayRow(square: square, isSelected: square.day == model.selected)
                            .id(square.day)
                            .onTapGesture { withAnimation(springy) { model.select(square.day) } }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .onAppear {
                if events.contains(where: { $0.day == model.selected }) { proxy.scrollTo(model.selected, anchor: .top) }
            }
            .onChange(of: model.selected) { day in
                guard events.contains(where: { $0.day == day }) else { return }
                withAnimation(springy) { proxy.scrollTo(day, anchor: .top) }
            }
        }
    }
}

/// The Buddha on Buddhist holy days (ថ្ងៃសីល), from the `buddhist` image in
/// Assets.xcassets, or a meditating figure if the image is missing.
struct HolyDayIcon: View {
    var size: CGFloat = 12

    /// The same, for drawing on a canvas.
    static var drawing: Image {
        NSImage(named: "buddhist").map { Image(nsImage: $0).interpolation(.high) } ?? Image(systemName: "figure.mind.and.body")
    }

    var body: some View {
        if let image = NSImage(named: "buddhist") {
            // Taller than wide: keep its shape at the text's height.
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(height: size * 1.25)
        } else {
            Image(systemName: "figure.mind.and.body")
                .font(.app(size: size * 0.9, weight: .semibold))
                .foregroundStyle(.orange)
        }
    }
}

/// A day with its events, as in the list under a printed calendar: the
/// weekday and date on the left, a card per event on the right.
private struct EventDayRow: View {
    let square: KhmerMonthDay
    let isSelected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 0) {
                Text(KhmerMonth.weekdayNames[KhmerDateText.calendar.component(.weekday, from: square.day.date()) - 1])
                    .font(.app(size: 11))
                    .foregroundStyle(.secondary)
                Text("\(square.day.day)")
                    .font(.app(size: 18, weight: .semibold, design: .rounded))
            }
            .frame(width: 32)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(square.holidays.enumerated()), id: \.offset) { _, holiday in
                    EventCard(holiday: holiday, isSelected: isSelected)
                }
            }
        }
        .contentShape(Rectangle())
    }
}

private struct EventCard: View {
    let holiday: KhmerHoliday
    let isSelected: Bool

    private var color: Color { holiday.isPublic ? .red : .blue }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                // The Khmer name already says which day: (ថ្ងៃទី១).
                Text("\(holiday.khmerName) (\(holiday.name.replacingOccurrences(of: #" \(Day \d\)"#, with: "", options: .regularExpression)))")
                    .font(.app(size: 12))
                    .foregroundStyle(color)
                    .fixedSize(horizontal: false, vertical: true)
                if let note = holiday.note {
                    Label(note, systemImage: "exclamationmark.triangle")
                        .font(.app(size: 10))
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 4)
            sourceBadge
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.1) : Color.primary.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.12))
        )
    }

    private var sourceBadge: some View {
        let (icon, color, help): (String, Color, String) = switch holiday.source {
        case .both: ("checkmark.seal.fill", .green, localized(km: "ប្រតិទិនខ្មែរ និងបញ្ជីផ្លូវការរបស់ Google ត្រូវគ្នាលើថ្ងៃនេះ", en: "The Khmer calendar and Google's official list agree on this day"))
        case .google: ("globe", .blue, localized(km: "មានតែក្នុងបញ្ជីផ្លូវការរបស់ Google ឧ. ថ្ងៃឈប់សម្រាកពិសេស", en: "Only in Google's official list, e.g. a special day off"))
        case .calculated: ("function", .secondary, localized(km: "គណនាពីប្រតិទិនខ្មែរ និងច្បាប់", en: "Worked out from the Khmer calendar and the law"))
        }
        return Image(systemName: icon)
            .font(.app(size: 11))
            .foregroundStyle(color)
            .help(help)
    }
}
