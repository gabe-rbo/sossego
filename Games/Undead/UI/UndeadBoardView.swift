import SuiteCore
import SuiteUI
import SwiftUI
import UndeadRules

/// Os totais, o tabuleiro e as pistas em volta. As casas são de um `GridBoard`; as pistas ficam por fora dele.
struct UndeadBoardView: View {
    let state: UndeadState
    let analysis: UndeadAnalysis
    let hint: UndeadHint?
    let session: GameSession<UndeadRules>
    let requestHint: () -> Void

    /// A pista cujo olhar aparece desenhado.
    @State private var traced: Int?
    /// A casa e o botão de um clique ainda no ar.
    @State private var pressed: GridPoint?

    private var board: UndeadBoard { state.board }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 22) { ForEach(UndeadMonster.allCases, id: \.self) { total($0) } }
                .frame(height: 34)
            GeometryReader { proxy in
                let layout = UndeadLayout(size: board.size, fitting: proxy.size)
                let painter = UndeadPainter(state: state, analysis: analysis, layout: layout, hint: hint, traced: traced)
                ZStack {
                    Canvas { context, _ in painter.draw(&context) }
                        .contentShape(.rect)
                        .gesture(SpatialTapGesture().onEnded { tap in
                            guard let clue = board.clues.indices.first(where: { layout.rect(ofClue: $0).contains(tap.location) }) else { return }
                            traced = traced == clue ? nil : clue
                        })
                        .accessibilityLabel("Pistas da borda")
                        .accessibilityChildren { accessibleClues(layout) }
                    GridBoard(size: board.size, maximumCell: layout.cell, label: label, onPointer: point, onKey: key, draw: { _, _ in })
                        .frame(width: layout.field.width, height: layout.field.height)
                }
                .frame(width: layout.whole.width, height: layout.whole.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onChange(of: board) { traced = nil }
        .onChange(of: state) { pressed = nil }
    }

    // MARK: Totais

    private func total(_ monster: UndeadMonster) -> some View {
        let placed = analysis.placed[monster.rawValue], total = board.totals[monster.rawValue], isOver = placed > total
        return HStack(spacing: 7) {
            Canvas { context, size in
                MonsterArt.draw(monster, at: CGPoint(x: size.width / 2, y: size.height / 2), size: min(size.width, size.height) * 0.92, &context)
            }
            .frame(width: 26, height: 26)
            Text("\(placed) de \(total)")
                .font(.callout.weight(.medium)).monospacedDigit()
                // O sublinhado avisa do excesso sem depender da cor.
                .underline(isOver)
                .foregroundStyle(isOver ? Theme.error : placed == total ? Theme.faintInk : Theme.ink)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 3)
        .overlay { if hint?.total == monster { Capsule().strokeBorder(Theme.selection, lineWidth: 2) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(monster.plural.prefix(1).uppercased() + monster.plural.dropFirst()): \(placed) de \(total)" + (isOver ? ", demais" : ""))
    }

    // MARK: Jogadas

    private func put(_ mark: UndeadMark, at cell: Int) { session.play(UndeadMove(mark, at: cell)) }

    private func cycle(_ cell: Int) {
        switch state.marks[cell].monster {
        case .ghost: put(UndeadMark(.vampire), at: cell)
        case .vampire: put(UndeadMark(.zombie), at: cell)
        case .zombie: put(.empty, at: cell)
        case nil: put(UndeadMark(.ghost), at: cell)
        }
    }

    /// Passa pelos três pares possíveis.
    private func cycleNote(_ cell: Int) {
        let next: UInt8 = switch state.marks[cell].bits {
        case 0b011: 0b101
        case 0b101: 0b110
        case 0b110: 0b111
        default: 0b011
        }
        put(UndeadMark(bits: next)!, at: cell)
    }

    private func cell(_ point: GridPoint) -> Int? {
        let index = board.size.index(point)
        return board.mirrors[index] == nil ? index : nil
    }

    private func point(_ event: GridPointerEvent) {
        switch event.phase {
        case .began: pressed = session.acceptsInput ? event.cell : nil
        case .moved: break
        case .ended:
            guard let start = pressed else { return }
            pressed = nil
            guard event.cell == start, let cell = cell(start) else { return }
            if event.button == .secondary { cycleNote(cell) } else { cycle(cell) }
        }
    }

    // MARK: Teclado

    private func key(_ point: GridPoint, _ press: KeyPress) -> Bool {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return false }
        let cell = cell(point), isNote = press.modifiers.contains(.shift)
        func choose(_ monster: UndeadMonster) {
            guard let cell else { return }
            if isNote {
                if let mark = state.marks[cell].toggling(monster) { put(mark, at: cell) }
            } else {
                put(state.marks[cell].monster == monster ? .empty : UndeadMark(monster), at: cell)
            }
        }
        let action: () -> Void
        switch press.characters.lowercased() {
        case " ": action = { if let cell { if isNote { cycleNote(cell) } else { cycle(cell) } } }
        case "f": action = { choose(.ghost) }
        case "v": action = { choose(.vampire) }
        case "z": action = { choose(.zombie) }
        case "\u{7F}", "\u{8}": action = { if let cell { put(.empty, at: cell) } }
        case "l": action = { trace(isNote ? -1 : 1) }
        case "\u{1B}": action = { traced = nil }
        case "h": action = requestHint
        default: return false
        }
        // Segurar a tecla não repete a ação.
        if press.phase == .down { action() }
        return true
    }

    /// Passa para a pista seguinte, dando a volta no tabuleiro.
    private func trace(_ step: Int) {
        let count = board.clues.count
        let next = traced.map { ($0 + step + count) % count } ?? (step > 0 ? 0 : count - 1)
        traced = next
        AccessibilityNotification.Announcement(label(clue: next)).post()
    }

    // MARK: VoiceOver

    private func accessibleClues(_ layout: UndeadLayout) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(board.clues.indices, id: \.self) { clue in
                let frame = layout.rect(ofClue: clue)
                Rectangle()
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .accessibilityLabel(label(clue: clue))
                    .accessibilityAction { traced = traced == clue ? nil : clue }
            }
        }
    }

    private func label(clue: Int) -> String {
        let (point, direction) = UndeadBoard.entry(ofClue: clue, board.size)
        let place = switch direction {
        case .down: "Acima da coluna \(point.column + 1)"
        case .up: "Abaixo da coluna \(point.column + 1)"
        case .right: "À esquerda da linha \(point.row + 1)"
        case .left: "À direita da linha \(point.row + 1)"
        }
        var parts = ["\(place): \(quantity(board.clues[clue], "monstro à vista", "monstros à vista"))"]
        switch analysis.clues[clue] {
        case .pending: break
        case .satisfied: parts.append("certo")
        case .tooMany: parts.append("há monstros demais")
        case .tooFew: parts.append("faltam monstros")
        }
        if hint?.clues.contains(clue) == true { parts.append("destacada pela dica") }
        return parts.joined(separator: ", ")
    }

    private func label(_ point: GridPoint) -> String {
        let index = board.size.index(point), mark = state.marks[index]
        var parts = ["Linha \(point.row + 1), coluna \(point.column + 1)"]
        if let mirror = board.mirrors[index] {
            parts.append(mirror == .risingRight ? "espelho que sobe para a direita" : "espelho que sobe para a esquerda")
        } else if let monster = mark.monster {
            parts.append(monster.name)
        } else {
            parts.append(mark == .empty ? "vazia" : "anotação: " + mark.monsters.map(\.name).joined(separator: " ou "))
        }
        if hint?.move.changes.contains(where: { $0.cell == index }) == true { parts.append("indicada pela dica") }
        return parts.joined(separator: ", ")
    }
}
