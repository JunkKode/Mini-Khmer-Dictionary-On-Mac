//
//  MonthPicker.swift
//  Mini Khmer Dictionary
//

import SwiftUI

/// The twelve months with every year beside them, dropped down from the title. Picking
/// a year moves the calendar there and stays open; picking a month closes it.
struct MonthPicker: View {
    @ObservedObject var model: CalendarModel

    private static let rowHeight: CGFloat = 28

    var body: some View {
        HStack(spacing: 0) {
            months
            Divider()
            years
        }
        .frame(width: 316, height: 208)
        .background(.regularMaterial)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
    }

    private var years: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 2) {
                    ForEach(KhmerLunarCalendar.supportedYears, id: \.self) { year in
                        PickerCell(isPicked: year == model.month.year, isNow: year == model.today.year) {
                            model.goToMonth(year: year, month: model.month.month)
                        } label: {
                            Text(localized(km: KhmerDateText.digits(String(year)), en: String(year)))
                                .font(.app(size: 13, weight: .semibold))
                        }
                        .frame(height: Self.rowHeight)
                        .id(year)
                    }
                }
                .padding(6)
            }
            .onAppear { proxy.scrollTo(model.month.year, anchor: .center) }
        }
        .frame(width: 76)
    }

    private var months: some View {
        VStack(spacing: 4) {
            ForEach(0..<4, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(1..<4, id: \.self) { column in
                        let month = row * 3 + column
                        PickerCell(
                            isPicked: month == model.month.month,
                            isNow: month == model.today.month && model.month.year == model.today.year
                        ) {
                            model.goToMonth(year: model.month.year, month: month)
                            model.closeMonthPicker()
                        } label: {
                            VStack(spacing: 0) {
                                Text(KhmerDateText.months[month - 1])
                                    .font(.app(size: 12.5, weight: .semibold))
                                Text(KhmerMonth.englishMonth(month).prefix(3))
                                    .font(.app(size: 9.5))
                                    .opacity(0.7)
                            }
                        }
                        .accessibilityLabel(localized(km: KhmerDateText.months[month - 1], en: KhmerMonth.englishMonth(month)))
                    }
                }
            }
        }
        .padding(8)
    }
}

private struct PickerCell<Label: View>: View {
    let isPicked: Bool
    let isNow: Bool
    let action: () -> Void
    @ViewBuilder let label: Label
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            label
                .lineLimit(1)
                .foregroundStyle(isPicked ? Color.white : isNow ? Color.accentColor : Color.primary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isPicked ? Color.accentColor : Color.primary.opacity(isHovered ? 0.08 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}
