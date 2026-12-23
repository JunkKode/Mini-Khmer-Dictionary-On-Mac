//
//  CalculatorView.swift
//  Mini Khmer Dictionary
//

import SwiftUI

struct CalculatorView: View {
    @ObservedObject var model: CalculatorModel
    
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    modeBar
                    Divider()
                    switch model.mode {
                        case .simple: SimpleCalculatorView(model: model)
                        case .smart: SmartCalculatorView(model: model)
                        case .grid: GridCalculatorView(grid: model.grid)
                    }
                }
                .frame(maxWidth: .infinity)
                
                if model.mode != .grid {
                    Divider()
                    
                    CalculationHistoryView(model: model)
                        .frame(width: 206)
                }
            }
            .frame(maxHeight: .infinity)
            .overlay(alignment: .bottom) { copyToast }
            
            Divider()
            
            footer
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: model.copiedText)
    }
    
    private var modeBar: some View {
        HStack(spacing: 10) {
            Picker(localized("tab.calculate"), selection: $model.mode) {
                Text(localized(km: "សាមញ្ញ", en: "Simple")).tag(CalculatorMode.simple)
                Text(localized(km: "ឆ្លាតវៃ", en: "Smart")).tag(CalculatorMode.smart)
                Text(localized(km: "តារាង", en: "Grid")).tag(CalculatorMode.grid)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()
            .help(localized(km: "សាមញ្ញ៖ ប៊ូតុងគិតលេខប្រចាំថ្ងៃ · ឆ្លាតវៃ៖ វាយកន្សោម និងរូបមន្ត · តារាង៖ តារាងក្រឡាខ្នាតតូច", en: "Simple: a keypad for everyday sums · Smart: type expressions and spreadsheet formulas · Grid: a small sheet of cells"))
            
            Text(modeDescription)
                .font(.app(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
    
    private var modeDescription: String {
        switch model.mode {
            case .simple: localized(km: "ម៉ាស៊ីនគិតលេខប៊ូតុង", en: "Keypad calculator")
            case .smart: localized(km: "កន្សោម និងរូបមន្ត =FORMULAS", en: "Expressions and =FORMULAS")
            case .grid: localized(km: "ក្រឡា រូបមន្ត = និងសេចក្តីយោង A1", en: "Cells, =formulas and A1 references")
        }
    }
    
    @ViewBuilder
    private var footer: some View {
        if model.mode == .grid {
            GridFooter(grid: model.grid)
        } else {
            calculatorFooter
        }
    }
    
    private var calculatorFooter: some View {
        HStack(spacing: 8) {
            Text(summary)
                .font(.app(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            
            Spacer(minLength: 6)
            
            switch model.mode {
                case .smart:
                    if model.completion != nil {
                        KeyHint(keys: "\u{21E5}", label: localized(km: "បំពេញ", en: "Complete"))
                        KeyHint(keys: "\u{2191}\u{2193}", label: localized(km: "ជ្រើស", en: "Choose"))
                    } else {
                        KeyHint(keys: "\u{23CE}", label: localized(km: "រក្សាទុក", en: "Save"))
                        KeyHint(keys: "\u{2191}\u{2193}", label: localized(km: "ប្រវត្តិ", en: "History"))
                    }
                case .simple:
                    KeyHint(keys: "\u{23CE}", label: localized(km: "ស្មើ", en: "Equals"))
                    KeyHint(keys: "\u{2191}\u{2193}", label: localized(km: "ប្រវត្តិ", en: "History"))
                case .grid:
                    EmptyView()
            }
            KeyHint(keys: "\u{2318}C", label: localized(km: "ចម្លងលទ្ធផល", en: "Copy result"))
            KeyHint(keys: "esc", label: localized(km: "សម្អាត", en: "Clear"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }
    
    private var summary: String {
        let count = model.history.records.count
        return count == 0
            ? localized("tab.calculate")
            : localized(km: "\(count) ក្នុងប្រវត្តិ", en: "\(count) in history")
    }
    
    @ViewBuilder
    private var copyToast: some View {
        if let copied = model.copiedText {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Text(localized("common.copied"))
                    .foregroundStyle(.secondary)
                Text(copied)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .font(.app(size: 12))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.regularMaterial, in: Capsule())
            .overlay { Capsule().strokeBorder(Color.primary.opacity(0.08)) }
            .shadow(color: .black.opacity(0.18), radius: 8, y: 2)
            .padding(.bottom, 10)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityHidden(true)
        }
    }
}

private struct GridFooter: View {
    @ObservedObject var grid: GridModel
    
    var body: some View {
        HStack(spacing: 8) {
            Text(summary)
                .font(.app(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            
            Spacer(minLength: 6)
            
            if grid.isEditing {
                if grid.completion != nil {
                    KeyHint(keys: "\u{21E5}", label: localized(km: "បំពេញ", en: "Complete"))
                } else {
                    KeyHint(keys: "\u{23CE}", label: localized(km: "បញ្ចូល", en: "Enter"))
                    KeyHint(keys: "\u{21E5}", label: localized(km: "ក្រឡាបន្ទាប់", en: "Next cell"))
                }
                KeyHint(keys: "esc", label: localized("common.cancel"))
            } else {
                KeyHint(keys: "F2", label: localized(km: "កែសម្រួល", en: "Edit"))
                KeyHint(keys: "\u{21E7}\u{2190}\u{2192}", label: localized(km: "ពង្រីក", en: "Extend"))
                KeyHint(keys: "\u{232B}", label: localized(km: "សម្អាត", en: "Clear"))
                KeyHint(keys: "\u{2318}C", label: localized(km: "ចម្លង", en: "Copy"))
                KeyHint(keys: "\u{2318}Z", label: localized(km: "មិនធ្វើវិញ", en: "Undo"))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
    }
    
    private var summary: String {
        let filled = grid.sheet.inputs.count
        let size = "\(grid.sheet.columns) × \(grid.sheet.rows)"
        return filled == 0
            ? localized(km: "តារាង \(size)", en: "Grid \(size)")
            : localized(km: "\(filled) នៃ \(grid.sheet.columns * grid.sheet.rows) ក្រឡា", en: "\(filled) of \(grid.sheet.columns * grid.sheet.rows) cells")
    }
}
