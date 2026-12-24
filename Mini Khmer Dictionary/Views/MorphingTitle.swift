//
//  MorphingTitle.swift
//  Mini Khmer Dictionary
//

import AppKit
import SwiftUI

/// A title that turns into the next one letter by letter: letters both have
/// slide to their new places, the others roll out one way as new ones follow
/// them in, from left to right. Khmer goes by each letter and sign as drawn,
/// so មេសា hands its ស and ា over to ឧសភា, and the ម and ក of មករា change
/// places in កុម្ភៈ.
struct MorphingTitle: View {
    let text: String
    /// Rises with later titles, which come in from below; earlier ones come
    /// from above.
    let order: Int
    var size: CGFloat
    var weight = NSFont.Weight.bold
    var color = Color.primary
    var showsChevron = false
    /// Whether letters are placed from the right edge.
    var isTrailing = false
    /// Whether letters stay within their word, for a line that always has the
    /// same words in the same places, such as a date.
    var byWord = false
    let height: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var morph = TitleMorph()
    @State private var isMoving = false
    @State private var shownOrder = 0

    var body: some View {
        TimelineView(.animation(paused: !isMoving)) { timeline in
            let isDone = morph.step(to: timeline.date)
            Canvas { context, canvas in
                // Read here so each frame is drawn anew.
                _ = timeline.date
                draw(in: context, size: canvas)
            }
            .onChange(of: isDone && isMoving) { if $0 { isMoving = false } }
        }
        .frame(height: height)
        .onAppear {
            shownOrder = order
            morph.show(text, font: font, chevron: showsChevron, fromEnd: isTrailing, byWord: byWord, travel: 0, animated: false)
        }
        .onChange(of: Title(text: text, order: order)) { title in
            let travel = height * 0.62 * (title.order < shownOrder ? -1 : 1)
            shownOrder = title.order
            morph.show(title.text, font: font, chevron: showsChevron, fromEnd: isTrailing, byWord: byWord, travel: reduceMotion ? 0 : travel, animated: !reduceMotion)
            isMoving = true
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    private struct Title: Equatable {
        let text: String
        let order: Int
    }

    private var font: NSFont { .app(ofSize: size, weight: weight) }

    private var ink: CGColor {
        var ink = CGColor.black
        NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)?.performAsCurrentDrawingAppearance { ink = NSColor(color).cgColor }
        return ink
    }

    private func draw(in context: GraphicsContext, size canvas: CGSize) {
        // Khmer hangs further below the line than Latin does.
        let baseline = canvas.height * 0.62
        let origin = isTrailing ? canvas.width : 0
        let line = morph.restingLine
        let ink = ink
        if let line {
            // The font's own joins, once nothing moves.
            let resolved = context.resolve(Text(line.text).font(Font(font as CTFont)).foregroundColor(color))
            context.draw(resolved, at: CGPoint(x: origin + line.x, y: baseline - resolved.firstBaseline(in: CGSize(width: 400, height: 200))), anchor: .topLeading)
        }
        for glyph in morph.glyphs where glyph.opacity > 0.01 && glyph.text != " " {
            if let letter = glyph.letter {
                if line != nil { continue }
                var place = context
                place.opacity = glyph.opacity
                // As a font draws it: a filled outline would look thinner.
                place.withCGContext { context in
                    context.setFillColor(ink)
                    var id = letter.glyph
                    var position = CGPoint(x: origin + glyph.x.value, y: -(baseline + glyph.y.value - letter.rise))
                    context.scaleBy(x: 1, y: -1)
                    context.textMatrix = .identity
                    CTFontDrawGlyphs(letter.font, &id, &position, 1, context)
                }
                continue
            }
            let label = glyph.isChevron
                ? Text(Image(systemName: "chevron.down")).font(.app(size: size * 0.55, weight: .bold)).foregroundColor(.accentColor)
                : Text(glyph.text).font(Font(font as CTFont)).foregroundColor(color)
            let resolved = context.resolve(label)
            let room = CGSize(width: 400, height: 200)
            var place = context
            place.opacity = glyph.opacity
            place.draw(resolved, at: CGPoint(x: origin + glyph.x.value, y: baseline + glyph.y.value - resolved.firstBaseline(in: room) - (glyph.isChevron ? size * 0.09 : 0)), anchor: .topLeading)
        }
    }
}

/// Where every letter of a `MorphingTitle` is, moved along frame by frame so
/// a title can change again before the last change has finished.
@MainActor
private final class TitleMorph {
    /// A Khmer letter or sign as the font has it.
    struct Letter {
        let glyph: CGGlyph
        let font: CTFont
        /// How far it sits above the baseline.
        let rise: CGFloat
    }

    struct Glyph {
        /// A letter, or the name of a drawn Khmer one.
        let text: String
        var letter: Letter?
        var isChevron = false
        var x: Glide
        var y: Glide
        /// How far it travels while fading in or out.
        var travel: CGFloat = 1
        /// Seconds before it sets off.
        var delay = 0.0
        var isLeaving = false

        var opacity: Double { max(0, 1 - Double(abs(y.value / travel))) }
    }

    /// A spring that settles without swinging past.
    struct Glide {
        var value: CGFloat
        var target: CGFloat
        var velocity: CGFloat = 0

        var isSettled: Bool { abs(value - target) < 0.1 && abs(velocity) < 2 }

        mutating func step(_ elapsed: Double) {
            let stiffness = 17.0
            let distance = value - target
            let pull = (velocity + stiffness * distance) * elapsed
            let decay = exp(-stiffness * elapsed)
            value = target + (distance + pull) * decay
            velocity = (velocity - stiffness * pull) * decay
            if isSettled { value = target; velocity = 0 }
        }
    }

    /// Something to place: a letter, sign or chevron.
    struct Piece {
        let text: String
        var x: CGFloat
        var letter: Letter?
        /// Signs set off together with the letter they belong to.
        var cluster = 0
    }

    private(set) var glyphs: [Glyph] = []
    /// The whole Khmer line and where it starts, while nothing moves.
    var restingLine: (text: String, x: CGFloat)? { isResting ? line : nil }
    private var line: (text: String, x: CGFloat)?
    private var isResting = true
    private var last: Date?

    func show(_ text: String, font: NSFont, chevron: Bool, fromEnd: Bool, byWord: Bool = false, travel: CGFloat, animated: Bool) {
        let width = (text as NSString).size(withAttributes: [.font: font]).width
        let start = fromEnd ? -width : 0
        let isKhmer = text.unicodeScalars.contains { (0x1780...0x17FF).contains($0.value) }
        line = isKhmer ? (text, start) : nil
        var pieces = isKhmer ? KhmerLetters.pieces(of: text, font: font, byWord: byWord) : Self.pieces(of: text, font: font)
        for index in pieces.indices { pieces[index].x += start }
        if chevron {
            pieces.append(Piece(text: Self.chevron, x: start + width + font.pointSize * 0.35, cluster: pieces.count))
        }
        guard animated else {
            glyphs = pieces.map(Self.glyph)
            last = nil
            isResting = true
            return
        }

        let staying = glyphs.filter { !$0.isLeaving }
        var pairs = Self.shared(staying.map(\.text), pieces.map(\.text))
        if isKhmer { pairs += Self.swapped(staying, pieces, besides: pairs) }
        var next: [Glyph] = []
        isResting = false
        // A long line sweeps across in the time a short one takes.
        let pause = min(0.018, 0.25 / Double(max(staying.count, pieces.count, 1)))
        var stagger = 0.0
        for (index, glyph) in staying.enumerated() where !pairs.contains(where: { $0.old == index }) {
            var glyph = glyph
            glyph.isLeaving = true
            glyph.travel = abs(travel)
            glyph.y.target = -travel
            glyph.delay = stagger
            stagger += pause
            next.append(glyph)
        }
        stagger = 0
        var cluster: Int?
        for (index, piece) in pieces.enumerated() {
            if let pair = pairs.first(where: { $0.new == index }) {
                var glyph = staying[pair.old]
                glyph.x.target = piece.x
                glyph.letter = piece.letter
                next.append(glyph)
            } else {
                if let cluster, cluster != piece.cluster { stagger += pause }
                cluster = piece.cluster
                var glyph = Self.glyph(piece)
                glyph.y = Glide(value: travel, target: 0)
                glyph.travel = abs(travel)
                glyph.delay = stagger
                next.append(glyph)
            }
        }
        glyphs = glyphs.filter(\.isLeaving) + next
        last = nil
    }

    /// Moves everything on to `date`. Returns whether it has all arrived.
    func step(to date: Date) -> Bool {
        let elapsed = last.map { min(max(date.timeIntervalSince($0), 0), 1 / 20) } ?? 0
        last = date
        for index in glyphs.indices {
            glyphs[index].x.step(elapsed)
            glyphs[index].delay -= elapsed
            if glyphs[index].delay <= 0 { glyphs[index].y.step(elapsed) }
        }
        glyphs.removeAll { $0.isLeaving && $0.y.isSettled }
        isResting = glyphs.allSatisfy { $0.x.isSettled && $0.y.isSettled }
        return isResting
    }

    private static let chevron = "\u{1}"

    private static func glyph(_ piece: Piece) -> Glyph {
        Glyph(text: piece.text, letter: piece.letter, isChevron: piece.text == chevron,
              x: Glide(value: piece.x, target: piece.x), y: Glide(value: 0, target: 0))
    }

    private static func pieces(of text: String, font: NSFont) -> [Piece] {
        text.indices.enumerated().map { index, place in
            Piece(text: String(text[place]), x: (String(text[..<place]) as NSString).size(withAttributes: [.font: font]).width, cluster: index)
        }
    }

    /// The longest run of letters, in order, that both titles have.
    private static func shared(_ old: [String], _ new: [String]) -> [(old: Int, new: Int)] {
        var lengths = Array(repeating: Array(repeating: 0, count: new.count + 1), count: old.count + 1)
        for i in old.indices.reversed() {
            for j in new.indices.reversed() {
                lengths[i][j] = old[i] == new[j] ? lengths[i + 1][j + 1] + 1 : max(lengths[i + 1][j], lengths[i][j + 1])
            }
        }
        var pairs: [(old: Int, new: Int)] = []
        var i = 0, j = 0
        while i < old.count, j < new.count {
            if old[i] == new[j] {
                pairs.append((i, j)); i += 1; j += 1
            } else if lengths[i + 1][j] >= lengths[i][j + 1] {
                i += 1
            } else {
                j += 1
            }
        }
        return pairs
    }

    /// Khmer letters both titles have but in another order, each with the
    /// nearest one like it.
    private static func swapped(_ old: [Glyph], _ new: [Piece], besides pairs: [(old: Int, new: Int)]) -> [(old: Int, new: Int)] {
        var left = Set(old.indices.filter { index in old[index].letter != nil && !pairs.contains { $0.old == index } })
        var found: [(old: Int, new: Int)] = []
        for (index, piece) in new.enumerated() where piece.letter != nil && !pairs.contains(where: { $0.new == index }) {
            let same = left.filter { old[$0].text == piece.text }
            guard let nearest = same.min(by: { abs(old[$0].x.value - piece.x) < abs(old[$1].x.value - piece.x) }) else { continue }
            left.remove(nearest)
            found.append((nearest, index))
        }
        return found
    }
}

/// Khmer text as the separate letters and signs it is drawn with.
@MainActor
private enum KhmerLetters {
    static func pieces(of text: String, font: NSFont, byWord: Bool = false) -> [TitleMorph.Piece] {
        let clusters = clusters(of: text)
        var words: [Int] = []
        for cluster in clusters { words.append((words.last ?? 0) + (cluster.text == " " ? 1 : 0)) }
        var pieces: [TitleMorph.Piece] = []
        for run in runs(of: text, font: font) {
            let name = CTFontCopyPostScriptName(run.font) as String
            let sign = glyph(0x17B6, in: run.font)
            for (glyph, position, index) in run.glyphs {
                let cluster = clusters.lastIndex { $0.start <= index } ?? 0
                func add(_ glyph: CGGlyph, x: CGFloat) {
                    guard CTFontCreatePathForGlyph(run.font, glyph, nil)?.isEmpty == false else { return }
                    pieces.append(TitleMorph.Piece(text: byWord ? "\(words[cluster]) \(name) \(glyph)" : "\(name) \(glyph)", x: x, letter: .init(glyph: glyph, font: run.font, rise: position.y), cluster: cluster))
                }
                if let sign, let base = joined(in: clusters[cluster].text, font: run.font, sign: sign)[glyph] {
                    add(base, x: position.x)
                    add(sign, x: position.x + advance(glyph, in: run.font) - advance(sign, in: run.font))
                } else {
                    add(glyph, x: position.x)
                }
            }
        }
        return pieces
    }

    /// A consonant with its subscripts and vowels, and where it starts.
    private static func clusters(of text: String) -> [(text: String, start: Int)] {
        var clusters: [(text: String, start: Int)] = []
        var start = 0
        var previous: UInt32 = 0
        for scalar in text.unicodeScalars {
            if !clusters.isEmpty, previous == 0x17D2 || (0x17B6...0x17D3).contains(scalar.value) {
                clusters[clusters.count - 1].text.unicodeScalars.append(scalar)
            } else {
                clusters.append((String(scalar), start))
            }
            previous = scalar.value
            start += scalar.utf16.count
        }
        return clusters
    }

    private static var known: [String: [CGGlyph: CGGlyph]] = [:]

    /// The font joins a letter and ា into one shape. This gives, for each such
    /// shape in a cluster, the letter without its ា.
    private static func joined(in cluster: String, font: CTFont, sign: CGGlyph) -> [CGGlyph: CGGlyph] {
        guard cluster.unicodeScalars.contains("\u{17B6}") else { return [:] }
        let key = "\(CTFontCopyPostScriptName(font)) \(cluster)"
        if let joined = known[key] { return joined }
        var bare = cluster
        bare.unicodeScalars.removeAll { $0 == "\u{17B6}" }
        let with = runs(of: cluster, font: font as NSFont).flatMap(\.glyphs).map(\.glyph)
        let without = runs(of: bare, font: font as NSFont).flatMap(\.glyphs).map(\.glyph)
        var joined: [CGGlyph: CGGlyph] = [:]
        if with.count == without.count, !with.contains(sign) {
            for (shape, letter) in zip(with, without) where shape != letter && advance(shape, in: font) > advance(letter, in: font) {
                joined[shape] = letter
            }
        }
        known[key] = joined
        return joined
    }

    private static func runs(of text: String, font: NSFont) -> [(font: CTFont, glyphs: [(glyph: CGGlyph, position: CGPoint, index: Int)])] {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        return (CTLineGetGlyphRuns(line) as! [CTRun]).map { run in
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            var indices = [CFIndex](repeating: 0, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &positions)
            CTRunGetStringIndices(run, CFRange(), &indices)
            let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
            return (font, (0..<count).map { (glyphs[$0], positions[$0], indices[$0]) })
        }
    }

    private static func glyph(_ character: UInt16, in font: CTFont) -> CGGlyph? {
        var character = character, glyph: CGGlyph = 0
        return CTFontGetGlyphsForCharacters(font, &character, &glyph, 1) ? glyph : nil
    }

    private static func advance(_ glyph: CGGlyph, in font: CTFont) -> CGFloat {
        var glyph = glyph
        return CTFontGetAdvancesForGlyphs(font, .horizontal, &glyph, nil, 1)
    }
}
