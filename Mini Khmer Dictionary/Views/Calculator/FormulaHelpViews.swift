//
//  FormulaHelpViews.swift
//  Mini Khmer Dictionary
//

import SwiftUI

extension FormulaValue {
    var localizedTypeName: String {
        switch self {
        case .number: localized(km: "លេខ", en: "number")
        case .percent: localized(km: "ភាគរយ", en: "percentage")
        case .text: localized(km: "អត្ថបទ", en: "text")
        case .boolean: localized(km: "តម្លៃតក្កវិជ្ជា", en: "logical value")
        case .date: localized(km: "កាលបរិច្ឆេទ", en: "date")
        }
    }
}

extension FormulaFunction.Category {
    var localizedTitle: String {
        switch self {
        case .math: localized(km: "គណិតវិទ្យា", en: "Math")
        case .percentage: localized(km: "ភាគរយ", en: "Percentage")
        case .logical: localized(km: "តក្កវិជ្ជា", en: "Logical")
        case .text: localized(km: "អត្ថបទ", en: "Text")
        case .date: localized(km: "កាលបរិច្ឆេទ", en: "Date")
        case .khmer: localized(km: "ខ្មែរ", en: "Khmer")
        case .finance: localized(km: "ហិរញ្ញវត្ថុ", en: "Money")
        }
    }
}

extension FormulaFunction {
    /// Localized description of the function for tooltips, autocomplete, and menus.
    var localizedSummary: String {
        switch name {
        case "SUM": localized(km: "បូកចំនួនទាំងអស់បញ្ចូលគ្នា។", en: summary)
        case "AVERAGE": localized(km: "មធ្យមភាគនព្វន្តនៃចំនួនទាំងអស់។", en: summary)
        case "MIN": localized(km: "តម្លៃតូចបំផុតក្នុងចំណោមចំនួនទាំងអស់។", en: summary)
        case "MAX": localized(km: "តម្លៃធំបំផុតក្នុងចំណោមចំនួនទាំងអស់។", en: summary)
        case "COUNT": localized(km: "រាប់ចំនួនតម្លៃដែលជាលេខ។", en: summary)
        case "ROUND": localized(km: "បង្គត់ចំនួនតាមខ្ទង់ទសភាគដែលកំណត់។", en: summary)
        case "ROUNDUP": localized(km: "បង្គត់ឡើងឆ្ងាយពីសូន្យ។", en: summary)
        case "ROUNDDOWN": localized(km: "បង្គត់ចុះទៅរកសូន្យ។", en: summary)
        case "ABS": localized(km: "តម្លៃដាច់ខាតដោយគ្មានសញ្ញាដក។", en: summary)
        case "POWER": localized(km: "លើកលេខជាស្វ័យគុណ ដូចសញ្ញា ^ ។", en: summary)
        case "SQRT": localized(km: "ឫសការ៉េវិជ្ជមាន។", en: summary)
        case "MOD": localized(km: "សំណល់ក្រោយការចែក។", en: summary)
        case "PI": localized(km: "តម្លៃ π ដល់ ១៥ ខ្ទង់។", en: summary)
        case "PERCENTOF": localized(km: "ភាគរយនៃចំនួនមួយ៖ 15% នៃ 2000 គឺ 300។", en: summary)
        case "DISCOUNT": localized(km: "ចំនួនក្រោយដកភាគរយបញ្ចុះតម្លៃ។", en: summary)
        case "ADDPERCENT": localized(km: "ចំនួនបូកបន្ថែមភាគរយ ឧ. ពន្ធ ឬប្រាក់ចំណេញ។", en: summary)
        case "PERCENTAGE": localized(km: "គណនាថាផ្នែកមួយជាប៉ុន្មានភាគរយនៃសរុប៖ 300 នៃ 2000 គឺ 15%។", en: summary)
        case "PCTCHANGE": localized(km: "ភាគរយនៃការកើនឡើង ឬថយចុះធៀបនឹងតម្លៃដើម។", en: summary)
        case "IF": localized(km: "ផ្តល់តម្លៃមួយពេលលក្ខខណ្ឌពិត និងតម្លៃមួយទៀតពេលមិនពិត។", en: summary)
        case "AND": localized(km: "ពិត (TRUE) ពេលគ្រប់លក្ខខណ្ឌទាំងអស់ពិត។", en: summary)
        case "OR": localized(km: "ពិត (TRUE) ពេលមានលក្ខខណ្ឌយ៉ាងតិចមួយពិត។", en: summary)
        case "NOT": localized(km: "បញ្ច្រាសតម្លៃ TRUE និង FALSE។", en: summary)
        case "CONCAT": localized(km: "ភ្ជាប់អត្ថបទ ឬតម្លៃចូលគ្នាជាអត្ថបទតែមួយ។", en: summary)
        case "LEN": localized(km: "រាប់ចំនួនតួអក្សរក្នុងអត្ថបទ។", en: summary)
        case "TODAY": localized(km: "កាលបរិច្ឆេទថ្ងៃនេះ។ អាចបូក ឬដកថ្ងៃ៖ TODAY() + 30។", en: summary)
        case "KHMERWORDS": localized(km: "បំប្លែងលេខទៅជាអក្សរខ្មែរ។", en: summary)
        case "KHMERMONEY": localized(km: "បំប្លែងទឹកប្រាក់ជាអក្សរខ្មែរ៖ រៀលជាលំនាំដើម ឬ \"USD\"។", en: summary)
        case "KHMERDIGITS": localized(km: "បំប្លែងតម្លៃជាលេខខ្មែរ។", en: summary)
        case "FX": localized(km: "ប្តូរប្រាក់រវាងរូបិយប័ណ្ណតាមអត្រាក្នុងផ្ទាំងរូបិយប័ណ្ណ។", en: summary)
        case "PMT": localized(km: "ប្រាក់បង់តាមកាលកំណត់នៃកម្ចី (អវិជ្ជមានដូចក្នុងតារាង)។ អត្រាគិតតាមកាល៖ 12%/12។", en: summary)
        case "DATE": localized(km: "បង្កើតកាលបរិច្ឆេទពីឆ្នាំ ខែ និងថ្ងៃ។", en: summary)
        case "DAYS": localized(km: "ចំនួនថ្ងៃពីកាលបរិច្ឆេទចាប់ផ្តើមដល់បញ្ចប់។", en: summary)
        case "EDATE": localized(km: "កាលបរិច្ឆេទប៉ុន្មានខែមុន ឬក្រោយថ្ងៃចាប់ផ្តើម។", en: summary)
        case "LUNAR": localized(km: "កាលបរិច្ឆេទតាមប្រតិទិនចន្ទគតិខ្មែរ។", en: summary)
        default: summary
        }
    }

    /// `ROUND(number, digits)` with the argument being typed in bold.
    func signatureText(activeArgument argument: Int) -> Text {
        let active = parameterIndex(forArgument: argument)
        var text = Text(name).foregroundColor(.purple).bold() + Text("(").foregroundColor(.secondary)
        for (index, parameter) in parameters.enumerated() {
            if index > 0 { text = text + Text(", ").foregroundColor(.secondary) }
            text = text + (index == active
                ? Text(parameter).bold().foregroundColor(.accentColor)
                : Text(parameter).foregroundColor(.secondary))
        }
        if isVariadic { text = text + Text(", …").foregroundColor(.secondary) }
        return text + Text(")").foregroundColor(.secondary)
    }
}

/// The function names that could complete what's being typed, floating under
/// a formula editor.
struct FormulaCompletionList: View {
    let completion: FormulaCompletion
    let selectedIndex: Int
    let functions: FormulaFunctionRegistry
    let onChoose: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(completion.names.enumerated()), id: \.element) { index, name in
                if let function = functions.function(named: name) {
                    CompletionRow(
                        function: function,
                        isSelected: index == selectedIndex,
                        onChoose: { onChoose(name) }
                    )
                }
            }
        }
        .padding(4)
        .frame(width: 330)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.1))
        )
        .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
    }
}

private struct CompletionRow: View {
    let function: FormulaFunction
    let isSelected: Bool
    let onChoose: () -> Void

    var body: some View {
        Button(action: onChoose) {
            VStack(alignment: .leading, spacing: 2) {
                Text(function.signature)
                    .font(.app(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                Text(function.localizedSummary)
                    .font(.app(size: 10))
                    .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isSelected ? Color.accentColor : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}
