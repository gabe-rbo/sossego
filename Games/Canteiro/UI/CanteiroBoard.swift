import CanteiroRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O jardim, a mão e o resumo. Guarda a peça que está na mão de quem joga.
struct CanteiroBoard: View {
    let facts: CanteiroFacts
    let session: GameSession<CanteiroRules>
    let layout: CanteiroLayout
    let showsCorners: Bool

    /// A peça escolhida.
    private struct Held: Equatable {
        var piece: CanteiroPiece
        var orientation: Int
        /// A casa sob o quadrado por onde ela é segurada. `nil` enquanto não está sobre o jardim.
        var cursor: GridPoint?
        /// Posta pelo teclado: o mouse saindo do jardim não a esconde.
        var isKeyboard = false
    }

    private struct Press {
        var location: CGPoint
        var hasMoved = false
        /// Apertou na mão, na peça que já estava escolhida: soltar sem arrastar a devolve.
        var returns = false
    }

    @State private var held: Held?
    @State private var press: Press?
    @State private var warning: String?
    @State private var shakes: CGFloat = 0
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var flower: CanteiroFlower { CanteiroFlower.all[facts.color] }
    private var side: Int { facts.side }

    var body: some View {
        ZStack(alignment: .topLeading) {
            CanteiroGardenView(facts: facts, cell: layout.cell, showsCorners: showsCorners, act: visit)
                .equatable()
                .overlay(alignment: .topLeading) { bloom }
                .overlay { ghost }
                .overlay { CanteiroPointer(origin: layout.garden.origin, handler: handle) }
                .modifier(Shake(animatableData: shakes))
                .placed(layout.garden)
            handTitle.placed(layout.handTitle)
            CanteiroHandView(facts: facts, layout: layout, chosen: held?.piece, orientation: held?.orientation,
                             act: choose)
                .equatable()
                .overlay { CanteiroPointer(origin: layout.hand.origin, handler: handle) }
                .placed(layout.hand)
            CanteiroSidePanel(
                facts: facts, message: message, isWarning: warning != nil, canTurn: held != nil,
                turn: { reshape { $0.turned($1) } }, flip: { reshape { $0.flipped($1) } })
                .placed(layout.panel)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: key)
        .onAppear { isFocused = true }
        .onChange(of: facts.color) { putBack() }
        .onChange(of: facts.state.planted.count) {
            warning = nil
            if let held, !facts.hand.contains(held.piece) { putBack() }
        }
    }

    private var handTitle: some View {
        Text("Mão de \(flower.name) · \(facts.hand.count) \(facts.hand.count == 1 ? "forma" : "formas")")
            .font(.callout.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    private var message: String {
        if let warning { return warning }
        if facts.state.isOver { return "Fim de jogo." }
        let person = facts.state.options.opponent.level == nil
        if facts.state.stuck.contains(facts.color) {
            return person ? "" : facts.hand.isEmpty ? "Você plantou tudo. Os outros continuam."
                : "Você parou: não há mais onde plantar. Os outros continuam."
        }
        if held != nil { return "Clique no jardim para plantar. R gira, F vira, Esc larga." }
        if !facts.isPersonsTurn { return "Aguarde a sua vez." }
        return facts.isFirst ? "Comece cobrindo a casa marcada." : "Escolha uma forma da mão."
    }

    // MARK: Sombra e efeito

    /// A peça na mão, onde ficaria se fosse plantada agora.
    private var ghost: some View {
        Canvas { context, _ in
            guard let held, let move = move(held), !facts.state.isOver else { return }
            let cell = layout.cell, points = move.cells
            if facts.problem(points) == nil {
                var layer = context
                layer.opacity = 0.85
                CanteiroStyle.drawBed(&layer, points, color: facts.color, cell: cell)
                context.stroke(CanteiroStyle.outline(points, cell: cell, inset: -1.5), with: .color(Theme.ink),
                               style: StrokeStyle(lineWidth: 2, lineCap: .square))
            } else {
                // Não cabe: sem a flor, riscada e com contorno tracejado.
                var body = Path()
                for point in points { body.addRect(CanteiroStyle.rect(point, cell)) }
                context.fill(body, with: .color(Theme.cell.opacity(0.75)))
                var hatch = context
                hatch.clip(to: body)
                var lines = Path()
                let length = cell * CGFloat(side)
                for x in stride(from: -length, through: length, by: max(5, cell * 0.3)) {
                    lines.move(to: CGPoint(x: x, y: length))
                    lines.addLine(to: CGPoint(x: x + length, y: 0))
                }
                hatch.stroke(lines, with: .color(Theme.error), lineWidth: max(1, cell * 0.07))
                context.stroke(CanteiroStyle.outline(points, cell: cell, inset: 0), with: .color(Theme.error),
                               style: StrokeStyle(lineWidth: max(2, cell * 0.11), dash: [cell * 0.3, cell * 0.18]))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Um clarão curto no canteiro que acabou de ser plantado.
    @ViewBuilder private var bloom: some View {
        if let last = facts.state.planted.last, !reduceMotion {
            CanteiroBloom(points: last.move.cells, cell: layout.cell)
                .id(facts.state.planted.count)
        }
    }

    // MARK: Peça na mão

    /// A jogada que a peça na mão faria, mantida dentro do jardim.
    private func move(_ held: Held) -> CanteiroRules.Move? {
        guard let cursor = held.cursor else { return nil }
        let grip = held.piece.grip(held.orientation)
        let row = max(0, min(cursor.row - grip.row, side - held.piece.height(held.orientation)))
        let column = max(0, min(cursor.column - grip.column, side - held.piece.width(held.orientation)))
        return CanteiroRules.Move(piece: held.piece, orientation: held.orientation, origin: GridPoint(row, column))
    }

    /// Leva a peça para a casa pedida, já contando o empurrão para dentro.
    private func carry(to point: GridPoint?) {
        guard var next = held else { return }
        next.cursor = point
        if let move = move(next) {
            let grip = next.piece.grip(next.orientation)
            next.cursor = GridPoint(move.origin.row + grip.row, move.origin.column + grip.column)
        }
        if next != held { held = next }
    }

    /// Pega uma forma da mão. Devolve `false` se ela não pode ser usada.
    @discardableResult private func take(_ piece: CanteiroPiece) -> Bool {
        warning = nil
        guard facts.hand.contains(piece), !facts.state.isOver else { return false }
        guard facts.plantable.contains(piece) else {
            refuse("Essa forma não cabe em lugar nenhum agora.")
            return false
        }
        if held?.piece != piece {
            held = Held(piece: piece, orientation: piece.resting, cursor: held?.cursor,
                        isKeyboard: held?.isKeyboard ?? false)
        }
        return true
    }

    private func putBack() {
        held = nil
        press = nil
        warning = nil
    }

    private func reshape(_ change: (CanteiroPiece, Int) -> Int) {
        guard var next = held else { return }
        warning = nil
        next.orientation = change(next.piece, next.orientation)
        let cursor = next.cursor
        held = next
        carry(to: cursor)
    }

    private func plant() {
        guard let current = held, let move = move(current) else { return }
        if let problem = facts.problem(move.cells) {
            refuse(problem)
        } else if !facts.isPersonsTurn || !session.play(move) {
            refuse("Espere a sua vez.")
        } else {
            held = nil
            warning = nil
            AccessibilityNotification.Announcement("\(flower.name) plantada").post()
        }
    }

    private func refuse(_ text: String) {
        warning = text
        AccessibilityNotification.Announcement(text).post()
        if !reduceMotion { withAnimation(.linear(duration: 0.3)) { shakes += 1 } }
    }

    // MARK: Mouse

    private func cellAt(_ location: CGPoint) -> GridPoint? {
        guard layout.garden.contains(location) else { return nil }
        let row = Int((location.y - layout.garden.minY) / layout.cell)
        let column = Int((location.x - layout.garden.minX) / layout.cell)
        return GridPoint(min(row, side - 1), min(column, side - 1))
    }

    private func handle(_ event: CanteiroPointer.Event) {
        switch event {
        case .down(let location):
            isFocused = true
            warning = nil
            press = Press(location: location)
            if let index = layout.slots.firstIndex(where: { $0.contains(location) }) {
                let piece = CanteiroPiece.all[index]
                press?.returns = held?.piece == piece
                if take(piece) {
                    held?.cursor = nil
                    held?.isKeyboard = false
                } else {
                    press = nil
                }
            } else if let point = cellAt(location) {
                if held == nil {
                    press = nil
                    if facts.isPersonsTurn { warning = "Escolha primeiro uma forma na mão." }
                } else {
                    held?.isKeyboard = false
                    carry(to: point)
                }
            }
        case .dragged(let location):
            guard var current = press, held != nil else { return }
            if hypot(location.x - current.location.x, location.y - current.location.y) > 4 { current.hasMoved = true }
            press = current
            if current.hasMoved { carry(to: cellAt(location)) }
        case .up(let location):
            guard let current = press else { return }
            press = nil
            if cellAt(location) != nil {
                // Um arrasto curto que não saiu da mão não planta nada.
                carry(to: cellAt(location))
                plant()
            } else if current.hasMoved || current.returns {
                held = nil
            }
        case .moved(let location):
            guard press == nil, held != nil else { return }
            if let point = cellAt(location) {
                let before = held?.cursor
                carry(to: point)
                // Perto da borda a peça não se move; um tremor do mouse não pode apagar o aviso.
                if held?.cursor != before {
                    held?.isKeyboard = false
                    warning = nil
                }
            } else if held?.isKeyboard == false, held?.cursor != nil {
                held?.cursor = nil
            }
        case .exited:
            if press == nil, held?.isKeyboard == false { held?.cursor = nil }
        case .turn:
            reshape { $0.turned($1) }
        }
    }

    // MARK: Teclado e VoiceOver

    /// Passa para a próxima forma que cabe em algum lugar.
    private func cycle(_ step: Int) {
        let choices = CanteiroPiece.all.filter(facts.plantable.contains)
        guard !choices.isEmpty else { return }
        let next: CanteiroPiece
        if let current = held?.piece {
            let after = step > 0 ? choices.first { $0.id > current.id } : choices.last { $0.id < current.id }
            next = after ?? (step > 0 ? choices.first! : choices.last!)
        } else {
            next = step > 0 ? choices.first! : choices.last!
        }
        show(next)
    }

    /// Pega a forma pelo teclado. Sem cursor no jardim, ela aparece em um lugar onde cabe.
    private func show(_ piece: CanteiroPiece) {
        let cursor = held?.cursor
        guard take(piece) else { return }
        held?.isKeyboard = true
        if cursor == nil, let move = facts.spot(for: piece, preferring: piece.resting) {
            let grip = piece.grip(move.orientation)
            held?.orientation = move.orientation
            held?.cursor = GridPoint(move.origin.row + grip.row, move.origin.column + grip.column)
        } else {
            carry(to: cursor)
        }
    }

    private func key(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]), !facts.state.isOver else {
            return .ignored
        }
        let direction: GridDirection? = switch press.key {
        case .upArrow: .up
        case .downArrow: .down
        case .leftArrow: .left
        case .rightArrow: .right
        default: nil
        }
        if let direction {
            warning = nil
            if let current = held, let cursor = current.cursor {
                held?.isKeyboard = true
                let next = cursor.moved(direction)
                if next.row >= 0, next.column >= 0, next.row < side, next.column < side { carry(to: next) }
            } else if let current = held {
                show(current.piece)
            } else {
                cycle(1)
            }
            return .handled
        }
        let text = press.characters.lowercased()
        if press.key == .tab || press.characters == "\u{19}" || text == "," || text == "." {
            warning = nil
            let back = press.characters == "\u{19}" || text == "," || (press.key == .tab && press.modifiers.contains(.shift))
            cycle(back ? -1 : 1)
            return .handled
        }
        if press.key == .escape {
            guard held != nil else { return .ignored }
            putBack()
            return .handled
        }
        if text == "r" {
            reshape { $0.turned($1) }
            return .handled
        }
        if text == "f" {
            reshape { $0.flipped($1) }
            return .handled
        }
        guard press.key == .space || press.key == .return else { return .ignored }
        // Segurar a tecla não planta duas vezes.
        guard press.phase == .down else { return .handled }
        warning = nil
        if held == nil {
            cycle(1)
        } else if held?.cursor == nil {
            show(held!.piece)
        } else {
            plant()
        }
        return .handled
    }

    /// VoiceOver ativou uma casa do jardim.
    private func visit(_ point: GridPoint) {
        guard held != nil else { return refuse("Escolha primeiro uma forma na mão.") }
        held?.isKeyboard = true
        carry(to: point)
        plant()
    }

    /// VoiceOver ativou uma forma da mão.
    private func choose(_ piece: CanteiroPiece) { show(piece) }

    private struct Shake: GeometryEffect {
        var animatableData: CGFloat

        func effectValue(size: CGSize) -> ProjectionTransform {
            ProjectionTransform(CGAffineTransform(translationX: 5 * sin(animatableData * .pi * 6), y: 0))
        }
    }
}

extension View {
    /// Põe a view no retângulo dado, contado do canto da área do jogo.
    fileprivate func placed(_ rect: CGRect) -> some View {
        frame(width: rect.width, height: rect.height, alignment: .topLeading)
            .offset(x: rect.minX, y: rect.minY)
    }
}

/// Aparece uma vez e some; nada fica animando depois.
private struct CanteiroBloom: View {
    let points: [GridPoint]
    let cell: CGFloat
    @State private var isFaded = false

    var body: some View {
        Canvas { context, _ in
            var body = Path()
            for point in points { body.addRect(CanteiroStyle.rect(point, cell)) }
            context.fill(body, with: .color(.white))
        }
        .opacity(isFaded ? 0 : 0.7)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { withAnimation(.easeOut(duration: 0.6)) { isFaded = true } }
    }
}
