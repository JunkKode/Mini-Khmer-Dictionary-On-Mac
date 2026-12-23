//
//  AppFont.swift
//  Mini Khmer Dictionary
//

import AppKit
import SwiftUI

/// The app's type: the system font, with Khmer in Khmer Digital, the
/// Ministry of Post and Telecommunications' typeface (Resources/Fonts, under
/// the SIL Open Font License). Use these in place of `.system`, whose Khmer
/// comes in one weight only.
extension NSFont {
    private struct Style: Hashable {
        let size: CGFloat
        let weight: CGFloat
        let design: NSFontDescriptor.SystemDesign
    }

    private static var made: [Style: NSFont] = [:]

    /// Khmer Digital by weight; missing files leave Khmer to the system.
    private static let khmer: [String: CTFontDescriptor] = Dictionary(uniqueKeysWithValues:
        ["Regular", "Medium", "SemiBold", "Bold"].compactMap { name in
            guard let url = Bundle.main.url(forResource: "KhmerDigital-\(name)", withExtension: "ttf", subdirectory: "Fonts"),
                  let font = (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?.first else { return nil }
            return (name, font)
        })

    static func app(ofSize size: CGFloat, weight: Weight = .regular, design: NSFontDescriptor.SystemDesign = .default) -> NSFont {
        let style = Style(size: size, weight: weight.rawValue, design: design)
        if let font = made[style] { return font }
        let system = systemFont(ofSize: size, weight: weight)
        var font = system.fontDescriptor.withDesign(design).flatMap { NSFont(descriptor: $0, size: size) } ?? system
        let name = weight >= .bold ? "Bold" : weight >= .semibold ? "SemiBold" : weight >= .medium ? "Medium" : "Regular"
        if let khmer = khmer[name] {
            // Asked for whatever the system font doesn't have, which is Khmer.
            let fallback = CTFontDescriptorCreateWithAttributes([kCTFontCascadeListAttribute: [khmer]] as CFDictionary)
            font = CTFontCreateCopyWithAttributes(font as CTFont, size, nil, fallback) as NSFont
        }
        made[style] = font
        return font
    }
}

extension NSFont.Weight {
    fileprivate static func >= (lhs: Self, rhs: Self) -> Bool { lhs.rawValue >= rhs.rawValue }
}

extension Font {
    static func app(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        let nsWeight: NSFont.Weight = switch weight {
        case .medium: .medium
        case .semibold: .semibold
        case .bold, .heavy, .black: .bold
        default: .regular
        }
        let nsDesign: NSFontDescriptor.SystemDesign = switch design {
        case .rounded: .rounded
        case .monospaced: .monospaced
        case .serif: .serif
        default: .default
        }
        return Font(NSFont.app(ofSize: size, weight: nsWeight, design: nsDesign) as CTFont)
    }

    static var appBody: Font { .app(size: 13) }
    static var appHeadline: Font { .app(size: 13, weight: .bold) }
    static var appCallout: Font { .app(size: 12) }
    static var appCaption: Font { .app(size: 10) }
}

extension Button where Label == Text {
    /// A button in the system's style, which only takes a font set on the
    /// title itself. `size` is 11 with `.controlSize(.small)`.
    init(appTitle title: String, size: CGFloat = 13, action: @escaping () -> Void) {
        self.init(action: action) { Text(title).font(.app(size: size)) }
    }
}
