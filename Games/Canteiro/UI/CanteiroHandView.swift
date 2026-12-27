import CanteiroRules
import SuiteCore
import SuiteUI
import SwiftUI

/// As 21 formas em miniatura. As plantadas deixam a vaga; as que não cabem em lugar nenhum ficam apagadas.
struct CanteiroHandView: View, Equatable {
    let facts: CanteiroFacts
    let layout: CanteiroLayout
    let chosen: CanteiroPiece?
    /// A forma escolhida aparece girada como está, mesmo com o ponteiro fora do jardim.
    let orientation: Int?
    let act: (CanteiroPiece) -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.facts.state == b.facts.state && a.layout == b.layout && a.chosen == b.chosen
            && a.orientation == b.orientation
    }

    private func slot(_ piece: CanteiroPiece) -> CGRect {
        layout.slots[piece.id].offsetBy(dx: -layout.hand.minX, dy: -layout.hand.minY)
    }

    var body: some View {
        Canvas { context, _ in
            for piece in CanteiroPiece.all { draw(piece, &context) }
        }
        .accessibilityLabel("Mão de \(CanteiroFlower.all[facts.color].name)")
        .accessibilityChildren { slots }
    }

    private func draw(_ piece: CanteiroPiece, _ context: inout GraphicsContext) {
        let box = slot(piece)
        var mini = layout.mini
        guard facts.hand.contains(piece) else {
            let dot = CGRect(x: box.midX - 2, y: box.midY - 2, width: 4, height: 4)
            context.fill(Path(ellipseIn: dot), with: .color(Theme.line))
            return
        }
        if chosen == piece {
            let back = Path(roundedRect: box.insetBy(dx: 1, dy: 1), cornerRadius: 6)
            context.fill(back, with: .color(Theme.selection.opacity(0.2)))
            context.stroke(back, with: .color(Theme.selection), lineWidth: 2)
        }
        var shown = piece.resting
        if chosen == piece, let orientation {
            shown = orientation
            // Em pé, a forma pode ser mais alta que a vaga.
            mini = min(mini, ((box.height - 3) / CGFloat(piece.height(shown))).rounded(.down),
                       ((box.width - 3) / CGFloat(piece.width(shown))).rounded(.down))
        }
        var layer = context
        layer.translateBy(x: (box.midX - CGFloat(piece.width(shown)) * mini / 2).rounded(),
                          y: (box.midY - CGFloat(piece.height(shown)) * mini / 2).rounded())
        if facts.plantable.contains(piece) || facts.state.isOver {
            CanteiroStyle.drawBed(&layer, piece.cells(shown), color: facts.color, cell: mini)
        } else {
            // Só o contorno, apagado: não depende de cor.
            var body = Path()
            for point in piece.cells(shown) { body.addRect(CanteiroStyle.rect(point, mini)) }
            layer.fill(body, with: .color(Theme.faintInk.opacity(0.18)))
            layer.stroke(CanteiroStyle.outline(piece.cells(shown), cell: mini, inset: 0.5),
                         with: .color(Theme.faintInk.opacity(0.6)), lineWidth: 1)
        }
    }

    private var slots: some View {
        ZStack(alignment: .topLeading) {
            ForEach(CanteiroPiece.all.filter(facts.hand.contains)) { piece in
                let box = slot(piece)
                Rectangle()
                    .frame(width: box.width, height: box.height)
                    .offset(x: box.minX, y: box.minY)
                    .accessibilityLabel(label(piece))
                    .accessibilityAddTraits(chosen == piece ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { act(piece) }
            }
        }
    }

    private func label(_ piece: CanteiroPiece) -> String {
        let orientation = piece.resting
        let size = piece.size == 1 ? "1 quadrado"
            : "\(piece.size) quadrados, \(piece.width(orientation)) de largura por \(piece.height(orientation)) de altura"
        return "Forma \(piece.id + 1): \(size)" + (facts.plantable.contains(piece) ? "" : ", não cabe agora")
    }
}
