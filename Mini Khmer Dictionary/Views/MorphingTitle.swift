//
//  MorphingTitle.swift
//  Mini Khmer Dictionary
//

import AppKit
import SwiftUI

/// A title that turns into the next one letter by letter: letters both have
/// slide to their new places, the others roll out one way as new ones follow
/// them in, from left to right.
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
    let height: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
            morph.show(text, font: font, chevron: showsChevron, fromEnd: isTrailing, travel: 0, animated: false)
        }
        .onChange(of: Title(text: text, order: order)) { title in
            let travel = height * 0.62 * (title.order < shownOrder ? -1 : 1)
            shownOrder = title.order
            morph.show(title.text, font: font, chevron: showsChevron, fromEnd: isTrailing, travel: reduceMotion ? 0 : travel, animated: !reduceMotion)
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

    private func draw(in context: GraphicsContext, size canvas: CGSize) {
        // Khmer hangs further below the line than Latin does.
        let baseline = canvas.height * 0.62
        let origin = isTrailing ? canvas.width : 0
        for glyph in morph.glyphs where glyph.opacity > 0.01 && glyph.text != " " {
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
    struct Glyph {
        let text: String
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

    private(set) var glyphs: [Glyph] = []
    private var last: Date?

    func show(_ text: String, font: NSFont, chevron: Bool, fromEnd: Bool, travel: CGFloat, animated: Bool) {
        var clusters = Self.clusters(of: text)
        func width(_ count: Int) -> CGFloat {
            (clusters.prefix(count).joined() as NSString).size(withAttributes: [.font: font]).width
        }
        var places = clusters.indices.map(width)
        if chevron {
            places.append(width(clusters.count) + font.pointSize * 0.35)
            clusters.append(Self.chevron)
        }
        if fromEnd {
            let end = width(clusters.count)
            places = places.map { $0 - end }
        }
        guard animated else {
            glyphs = zip(clusters, places).map { Self.glyph($0, x: $1) }
            last = nil
            return
        }

        let staying = glyphs.filter { !$0.isLeaving }
        let pairs = Self.shared(staying.map(\.text), clusters)
        var next: [Glyph] = []
        var stagger = 0.0
        for (index, glyph) in staying.enumerated() where !pairs.contains(where: { $0.old == index }) {
            var glyph = glyph
            glyph.isLeaving = true
            glyph.travel = abs(travel)
            glyph.y.target = -travel
            glyph.delay = stagger
            stagger += 0.018
            next.append(glyph)
        }
        stagger = 0
        for (index, cluster) in clusters.enumerated() {
            if let pair = pairs.first(where: { $0.new == index }) {
                var glyph = staying[pair.old]
                glyph.x.target = places[index]
                next.append(glyph)
            } else {
                var glyph = Self.glyph(cluster, x: places[index])
                glyph.y = Glide(value: travel, target: 0)
                glyph.travel = abs(travel)
                glyph.delay = stagger
                stagger += 0.018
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
        return glyphs.allSatisfy { $0.x.isSettled && $0.y.isSettled }
    }

    private static let chevron = "\u{1}"

    private static func glyph(_ text: String, x: CGFloat) -> Glyph {
        Glyph(text: text, isChevron: text == chevron, x: Glide(value: x, target: x), y: Glide(value: 0, target: 0))
    }

    /// Letters, with a Khmer consonant kept whole with its subscripts and
    /// vowels.
    private static func clusters(of text: String) -> [String] {
        var clusters: [String] = []
        for character in text {
            let joins = clusters.last?.unicodeScalars.last?.value == 0x17D2
                || (0x17B6...0x17D3).contains(character.unicodeScalars.first!.value)
            if joins, !clusters.isEmpty {
                clusters[clusters.count - 1].append(character)
            } else {
                clusters.append(String(character))
            }
        }
        return clusters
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
}
