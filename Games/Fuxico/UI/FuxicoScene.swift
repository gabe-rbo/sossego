import FuxicoRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Tudo o que só muda com a partida: mesa, colchas e placar. A escolha e o arrasto ficam por cima.
struct FuxicoScene: View, Equatable {
    /// Um lugar para onde ainda voa um fuxico: linha de 0 a 4, ou 5 para o chão.
    struct Landing: Hashable {
        let seat: Int
        let row: Int
        let index: Int
    }

    let state: FuxicoState
    let layout: FuxicoLayout
    /// A última pegada de cada lugar.
    let takes: [Int: FuxicoState.Taken]
    /// Mostrar o que a rodada anterior costurou.
    let showsSewing: Bool
    /// Ficam vazios até o voo chegar.
    let landing: Set<Landing>
    /// Em uma sala, mudam quando alguém entra ou sai.
    let names: [String]

    private var table: FuxicoTable { state.table }

    var body: some View {
        Canvas { context, _ in
            layout.apply(to: &context)
            if table.isOver { drawScores(&context) } else { drawMarket(&context) }
            drawMine(&context)
            for seat in 1..<layout.players { drawCard(&context, seat) }
        }
        .accessibilityHidden(true)
    }

    private func write(_ context: inout GraphicsContext, _ string: String, _ size: CGFloat, _ at: CGPoint,
                       anchor: UnitPoint = .center, weight: Font.Weight = .regular, color: Color = Theme.ink) {
        context.draw(Text(string).font(.system(size: size, weight: weight)).foregroundStyle(color),
                     at: at, anchor: anchor)
    }

    // MARK: Mesa

    private func drawMarket(_ context: inout GraphicsContext) {
        for basket in 0..<layout.basketCount {
            FuxicoArt.basket(&context, layout.basket(basket))
            for spot in layout.spots(basket: basket, table: table) {
                FuxicoArt.rosette(&context, color: spot.color, center: spot.center, diameter: layout.piece)
            }
        }
        let center = layout.center
        FuxicoArt.patch(&context, center, radius: center.height / 2)
        write(&context, "Centro", 11, CGPoint(x: center.minX + 26, y: center.midY), weight: .semibold)
        for color in 0..<5 {
            let at = layout.centerPiece(color), count = table.count(table.center, color)
            if count == 0 {
                context.stroke(FuxicoArt.circle(at, layout.piece * 0.34), with: .color(FuxicoArt.stitch),
                               style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
            } else {
                FuxicoArt.rosette(&context, color: color, center: at, diameter: layout.piece)
                write(&context, "×\(count)", 13, CGPoint(x: at.x + layout.piece / 2 + 2, y: at.y),
                      anchor: .leading, weight: .bold)
            }
        }
        if table.hasThimble {
            let slot = layout.centerSlot(5)
            FuxicoArt.thimble(&context, center: CGPoint(x: slot.midX - 3, y: slot.midY), size: layout.piece * 0.9)
        }
    }

    /// No fim, o lugar da mesa mostra de onde vieram os bônus.
    private func drawScores(_ context: inout GraphicsContext) {
        let box = layout.market.insetBy(dx: 30, dy: 0)
        FuxicoArt.patch(&context, box)
        let columns: [CGFloat] = [0.06, 0.34, 0.5, 0.66, 0.91]
        let height = min(18, (box.height - 12) / CGFloat(layout.players + 1))
        let top = box.midY - height * CGFloat(layout.players + 1) / 2
        func x(_ i: Int) -> CGFloat { box.minX + columns[i] * box.width }
        for (i, title) in ["Bônus finais", "Fileiras", "Colunas", "Cores", "Total"].enumerated() {
            write(&context, title, 11, CGPoint(x: x(i), y: top + height / 2), anchor: i == 0 ? .leading : .center,
                  weight: .semibold)
        }
        let winners = state.winners ?? []
        for seat in 0..<layout.players {
            let y = top + height * (CGFloat(seat) + 1.5)
            let bonus = state.bonuses(seat), weight: Font.Weight = winners.contains(seat) ? .bold : .regular
            let name = context.fitted(names[seat], font: .system(size: 12, weight: weight),
                                      width: x(1) - x(0) - (winners.contains(seat) ? 48 : 34))
            write(&context, name + (winners.contains(seat) ? " ★" : ""), 12, CGPoint(x: x(0), y: y),
                  anchor: .leading, weight: weight)
            let parts = [(bonus.rows, FuxicoTable.rowBonus), (bonus.columns, FuxicoTable.columnBonus),
                         (bonus.colors, FuxicoTable.colorBonus)]
            for (i, part) in parts.enumerated() {
                write(&context, part.0 == 0 ? "–" : "\(part.0) × \(part.1) = \(part.0 * part.1)", 12,
                      CGPoint(x: x(i + 1), y: y), weight: weight)
            }
            write(&context, "\(table.score(seat))", 13, CGPoint(x: x(4), y: y), weight: .bold)
        }
    }

    // MARK: Colchas

    private func drawBoard(_ context: inout GraphicsContext, seat: Int, side: CGFloat,
                           line: (Int, Int) -> CGRect, quilt: (Int, Int) -> CGRect, floor: (Int) -> CGRect) {
        let stitched = showsSewing && seat < state.lastSewing.count ? state.lastSewing[seat].sewn.map(\.place) : []
        for row in 0..<5 {
            for index in 0...row {
                let box = line(row, index)
                let hole = FuxicoArt.circle(CGPoint(x: box.midX, y: box.midY), side * 0.42)
                context.fill(hole, with: .color(Theme.cell))
                context.stroke(hole, with: .color(FuxicoArt.stitch),
                               style: StrokeStyle(lineWidth: 1, dash: [2.5, 2]))
                if index < table.lineCount(seat, row), let color = table.lineColor(seat, row),
                   !landing.contains(Landing(seat: seat, row: row, index: index)) {
                    FuxicoArt.rosette(&context, color: color, center: CGPoint(x: box.midX, y: box.midY),
                                      diameter: side * 0.9)
                }
            }
            for column in 0..<5 {
                let box = quilt(row, column), sewn = table.isSewn(seat, row, column)
                let square = Path(roundedRect: box.insetBy(dx: 1, dy: 1), cornerRadius: side * 0.14)
                context.fill(square, with: .color(sewn ? FuxicoArt.cloth : Theme.cell))
                context.stroke(square, with: .color(sewn ? FuxicoArt.stitch : Theme.line),
                               style: StrokeStyle(lineWidth: 1, dash: sewn ? [] : [3, 2]))
                FuxicoArt.rosette(&context, color: FuxicoTable.color(row: row, column: column),
                                  center: CGPoint(x: box.midX, y: box.midY), diameter: side * 0.82,
                                  opacity: sewn ? 1 : 0.24)
                if stitched.contains(GridPoint(row, column)) {
                    context.stroke(Path(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), cornerRadius: side * 0.16),
                                   with: .color(Theme.done), lineWidth: 2.5)
                }
            }
        }
        let items = table.floorItems(seat)
        for slot in 0..<7 {
            let box = floor(slot), at = CGPoint(x: box.midX, y: box.midY)
            let square = Path(roundedRect: box.insetBy(dx: 1, dy: 1), cornerRadius: side * 0.14)
            context.fill(square, with: .color(Theme.cell))
            context.stroke(square, with: .color(Theme.line), lineWidth: 1)
            if slot >= items.count || landing.contains(Landing(seat: seat, row: 5, index: slot)) { continue }
            if items[slot] == FuxicoTable.thimble {
                FuxicoArt.thimble(&context, center: at, size: box.width * 0.85)
            } else {
                FuxicoArt.rosette(&context, color: items[slot], center: at, diameter: box.width * 0.86)
            }
        }
    }

    private func drawMine(_ context: inout GraphicsContext) {
        drawBoard(&context, seat: 0, side: layout.cell, line: layout.lineSlot, quilt: layout.quilt,
                  floor: layout.floorSlot)
        for row in 0..<5 {
            write(&context, "\(row + 1)", 9, CGPoint(x: layout.line(row).minX - 2, y: layout.line(row).midY),
                  anchor: .trailing, color: Theme.faintInk)
            write(&context, "›", 14, CGPoint(x: layout.line(row).maxX + 7, y: layout.line(row).midY),
                  color: Theme.faintInk)
        }
        for slot in 0..<7 {
            let box = layout.floorSlot(slot)
            write(&context, "−\(FuxicoTable.floorCosts[slot])", 10, CGPoint(x: box.midX, y: box.maxY + 6),
                  weight: .semibold, color: Theme.error)
        }
        write(&context, "0 chão", 9, CGPoint(x: layout.floorSlot(0).minX - 2, y: layout.floorSlot(0).midY),
              anchor: .trailing, color: Theme.faintInk)
    }

    private func drawCard(_ context: inout GraphicsContext, _ seat: Int) {
        let card = layout.card(seat), side = layout.small
        FuxicoArt.patch(&context, card)
        let isTurn = !table.isOver && table.turn == seat
        if isTurn {
            context.stroke(Path(roundedRect: card, cornerRadius: 10), with: .color(Theme.selection), lineWidth: 2.5)
        }
        let y = card.minY + 13
        let name = context.fitted(names[seat], font: .system(size: 12, weight: .bold),
                                  width: card.width - (showsSewing ? 112 : 64))
        write(&context, "\(name) · \(table.score(seat)) pt", 12, CGPoint(x: card.minX + 9, y: y),
              anchor: .leading, weight: .bold)
        if showsSewing, seat < state.lastSewing.count {
            let item = state.lastSewing[seat], gained = item.sewn.reduce(0) { $0 + $1.points }
            var text = Text("+\(gained)").foregroundStyle(Theme.done)
            if item.floor > 0 { text = Text("\(text) \(Text("−\(item.floor)").foregroundStyle(Theme.error))") }
            context.draw(text.font(.system(size: 11, weight: .bold)), at: CGPoint(x: card.maxX - 8, y: y),
                         anchor: .trailing)
        }
        // O que acabou de fazer.
        let line = card.minY + 26
        if isTurn {
            write(&context, "escolhendo…", 10, CGPoint(x: card.minX + 9, y: line), anchor: .leading,
                  weight: .semibold, color: Theme.selection)
        } else if let taken = takes[seat] {
            write(&context, "pegou \(taken.count)", 10, CGPoint(x: card.minX + 9, y: line), anchor: .leading)
            FuxicoArt.rosette(&context, color: taken.move.color, center: CGPoint(x: card.minX + 54, y: line),
                              diameter: 11)
            var rest = taken.move.row == FuxicoRules.Move.floor ? "→ chão" : "→ linha \(taken.move.row + 1)"
            if taken.tookThimble { rest += " + dedal" }
            write(&context, rest, 10, CGPoint(x: card.minX + 62, y: line), anchor: .leading)
        }
        drawBoard(&context, seat: seat, side: side,
                  line: { layout.smallLineSlot(seat, $0, $1) }, quilt: { layout.smallQuilt(seat, $0, $1) },
                  floor: { layout.smallFloorSlot(seat, $0) })
        if let taken = takes[seat], !isTurn, taken.move.row < 5, table.lineCount(seat, taken.move.row) > 0 {
            let row = taken.move.row
            let box = layout.smallLineSlot(seat, row, row).union(layout.smallLineSlot(seat, row, 0))
            context.stroke(Path(roundedRect: box, cornerRadius: side / 2), with: .color(Theme.selection), lineWidth: 1.5)
        }
        let last = layout.smallFloorSlot(seat, 6)
        let cost = FuxicoTable.floorCosts.prefix(table.floorItems(seat).count).reduce(0, +)
        if cost > 0 {
            write(&context, "−\(cost)", 10, CGPoint(x: card.maxX - 6, y: last.midY), anchor: .trailing,
                  weight: .bold, color: Theme.error)
        }
    }
}
