import DominoRules
import SuiteUI
import SwiftUI

/// A mesa, a mão, o ponteiro e o teclado.
struct DominoTableView: View {
    let state: DominoState
    /// A pessoa pode agir agora (não há computador pensando nem jogo sendo criado).
    let canAct: Bool
    let isAutomatic: Bool
    /// Quantas jogadas a partida já teve.
    let position: Int
    let play: (DominoRules.Move) -> Bool

    /// A peça que espera a escolha da ponta.
    @State private var selected: DominoTile?
    @State private var end = DominoEnd.right
    @State private var cursor = 0
    @State private var isCursorVisible = false
    @State private var drag: Drag?
    /// A dobra de quando a partida acabou: o aviso do fim encolhe a tela, mas não rearruma a mesa.
    @State private var keptFold: CGFloat?
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Drag: Equatable {
        let tile: DominoTile
        var translation: CGSize
    }

    private struct AutoKey: Equatable {
        let position: Int
        let canAct: Bool
        let isAutomatic: Bool
    }

    private var names: DominoNames { DominoNames(state.options) }
    private var isMyTurn: Bool { canAct && state.phase == .play && state.turn == 0 }
    private var moves: [DominoRules.Move] { isMyTurn ? state.legalMoves : [] }
    /// Ordem de exibição; a das regras não muda.
    private var hand: [DominoTile] { state.hands[0].sorted { ($0.high, $0.low) < ($1.high, $1.low) } }
    private var motion: Animation? { reduceMotion ? nil : Theme.motion }

    var body: some View {
        GeometryReader { proxy in
            let screen = DominoScreenLayout(size: proxy.size, table: state.options.table)
            let ideal = DominoLayout.fold(for: screen.table.size)
            let fold = state.winner == nil ? ideal : keptFold ?? ideal
            let fit = DominoLayout.fit(DominoLayout.bounds(for: state.line, fold: fold), in: screen.table.size, fold: fold)
            ZStack(alignment: .topLeading) {
                table(screen, fit: fit, fold: fold)
                    .placed(in: screen.table, alignment: .topLeading)
                DominoSeatsView(state: state, screen: screen, canDraw: moves == [.draw]) { act(.draw) }
                bar.placed(in: screen.bar)
                handView(screen, fit: fit, fold: fold)
            }
            .onChange(of: ideal, initial: true) {
                if state.winner == nil { keptFold = ideal }
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(phases: .down, action: handleKey)
        .onChange(of: position) {
            selected = nil
            drag = nil
            cursor = min(cursor, max(0, state.hands[0].count - 1))
            announce()
        }
        .onChange(of: canAct) { if !canAct { selected = nil; drag = nil } }
        .task(id: AutoKey(position: position, canAct: canAct, isAutomatic: isAutomatic)) {
            guard isAutomatic, moves == [.draw] || moves == [.pass] else { return }
            let move = moves[0]
            try? await Task.sleep(for: .milliseconds(700))
            if !Task.isCancelled { _ = play(move) }
        }
    }

    // MARK: Mesa

    private func table(_ screen: DominoScreenLayout, fit: DominoLayout.Fit, fold: CGFloat) -> some View {
        let tiles = DominoLayout.tiles(for: state.line, fold: fold)
        let last = state.lastPlayed
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.primary.opacity(0.045))
                .contentShape(.rect)
                .onTapGesture {
                    selected = nil
                    isFocused = true
                }
                .accessibilityElement()
                .accessibilityLabel(tableLabel)
            ForEach(tiles) { item in
                let frame = fit.rect(item.spot.frame)
                let source = screen.source(of: last?.seat ?? 0, seats: state.options.table)
                let flight = CGSize(width: source.x - screen.table.minX - frame.midX,
                                    height: source.y - screen.table.minY - frame.midY)
                DominoTileView(first: item.first, second: item.second, isVertical: item.spot.isVertical, short: fit.scale)
                    .overlay {
                        if item.tile == last?.tile {
                            DominoStyle.shape(fit.scale).strokeBorder(Theme.selection, lineWidth: max(2, fit.scale * 0.1))
                        }
                    }
                    .position(x: frame.midX, y: frame.midY)
                    .transition(reduceMotion ? .identity
                        : .asymmetric(insertion: .offset(flight).combined(with: .opacity), removal: .opacity))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            targets(fit: fit, fold: fold)
        }
        .animation(motion, value: state.line)
    }

    private var tableLabel: String {
        guard let left = state.line.left, let right = state.line.right else { return "Mesa vazia" }
        var label = "Mesa com \(tileCount(state.line.placed.count)). Pontas: \(left) à esquerda e \(right) à direita."
        if let last = state.lastPlayed {
            label += " Última peça: \(last.tile.spokenName), \(last.seat == 0 ? "sua" : "de \(names.seat(last.seat).lowercased())")."
        }
        return label
    }

    /// A peça cujas pontas estão à mostra: a escolhida ou a arrastada.
    private var aiming: DominoTile? {
        guard isMyTurn else { return nil }
        if let drag, state.canPlay(drag.tile) { return drag.tile }
        return selected
    }

    private func ends(of tile: DominoTile) -> [DominoEnd] {
        state.canPlay(tile) ? DominoEnd.allCases.filter { state.line.fits(tile, $0) } : []
    }

    /// Se escolher a ponta muda alguma coisa.
    private func hasChoice(_ tile: DominoTile) -> Bool {
        ends(of: tile).count == 2 && state.line.left != state.line.right
    }

    @ViewBuilder private func targets(fit: DominoLayout.Fit, fold: CGFloat) -> some View {
        if let tile = aiming {
            ForEach(ends(of: tile), id: \.self) { side in
                let slot = fit.rect(DominoLayout.slot(for: state.line, end: side, isDouble: tile.isDouble, fold: fold).frame)
                let isMarked = selected != nil && isCursorVisible && side == end
                Button {
                    playTile(tile, side)
                } label: {
                    DominoStyle.shape(fit.scale)
                        .fill(Theme.glow.opacity(0.75))
                        .strokeBorder(isMarked ? DominoStyle.cursor : Theme.selection,
                                      style: StrokeStyle(lineWidth: isMarked ? 4 : 2.5, dash: isMarked ? [] : [5, 3]))
                        .overlay {
                            Image(systemName: side == .left ? "arrowtriangle.left.fill" : "arrowtriangle.right.fill")
                                .font(.system(size: max(10, fit.scale * 0.4)))
                                .foregroundStyle(.primary)
                        }
                        .frame(width: slot.width, height: slot.height)
                        .contentShape(.rect.inset(by: -6))
                }
                .buttonStyle(.plain)
                .position(x: slot.midX, y: slot.midY)
                .accessibilityLabel("Jogar na ponta \(side == .left ? "esquerda" : "direita")"
                    + (state.line.number(at: side).map { ", número \($0)" } ?? ""))
                // A peça da ponta também vale como alvo.
                if state.line.placed.count > 1, let placed = side == .left ? state.line.placed.first : state.line.placed.last,
                   let item = DominoLayout.tiles(for: state.line, fold: fold).first(where: { $0.tile == placed.tile }) {
                    let frame = fit.rect(item.spot.frame)
                    Button { playTile(tile, side) } label: {
                        DominoStyle.shape(fit.scale)
                            .strokeBorder(Theme.glow, lineWidth: 3)
                            .frame(width: frame.width + 4, height: frame.height + 4)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .position(x: frame.midX, y: frame.midY)
                    .accessibilityHidden(true)
                }
            }
        }
    }

    // MARK: Mão

    @ViewBuilder private func handView(_ screen: DominoScreenLayout, fit: DominoLayout.Fit, fold: CGFloat) -> some View {
        let tiles = hand
        let isOver = state.phase == .over
        let area = screen.handArea
        // No fim da rodada sobra lugar para a soma.
        let note: CGFloat = isOver ? 90 : 0
        let space = area.width - note
        let spacing: CGFloat = tiles.count > 10 ? 2 : 6
        let short = min(screen.hand, (space - spacing * CGFloat(max(0, tiles.count - 1))) / CGFloat(max(1, tiles.count)))
        let width = CGFloat(tiles.count) * short + CGFloat(max(0, tiles.count - 1)) * spacing
        let start = (area.width - width - note) / 2
        ForEach(Array(tiles.enumerated()), id: \.element) { index, tile in
            let fits = isMyTurn && state.canPlay(tile)
            let isSelected = selected == tile
            let isDragged = drag?.tile == tile
            let frame = CGRect(x: start + CGFloat(index) * (short + spacing),
                               y: area.maxY - 2 * short - (isSelected ? DominoScreenLayout.lift : 0),
                               width: short, height: 2 * short)
            DominoTileView(first: tile.low, second: tile.high, isVertical: true, short: short)
                .overlay {
                    if isMyTurn, !fits { DominoStyle.shape(short).fill(.black.opacity(0.25)) }
                    if isSelected { DominoStyle.shape(short).strokeBorder(Theme.selection, lineWidth: 3) }
                    if isCursorVisible, isFocused, isMyTurn, index == cursor {
                        DominoStyle.shape(short).inset(by: -3)
                            .stroke(DominoStyle.cursor, style: StrokeStyle(lineWidth: 3, dash: [5, 3]))
                    }
                }
                .offset(isDragged ? drag!.translation : .zero)
                // Fica parado enquanto o desenho acompanha o ponteiro.
                .overlay {
                    DominoPointer { translation, location, ended in
                        let moved = hypot(translation.width, translation.height) > 6
                        guard ended else {
                            if fits, moved { drag = Drag(tile: tile, translation: translation) }
                            return
                        }
                        drag = nil
                        isFocused = true
                        isCursorVisible = false
                        guard fits else { return }
                        if moved {
                            drop(tile, at: CGPoint(x: frame.minX + location.x, y: frame.minY + location.y),
                                 screen: screen, fit: fit, fold: fold)
                        } else {
                            activate(tile)
                        }
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Peça \(tile.spokenName)")
                .accessibilityValue(accessibilityValue(tile))
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { activate(tile) }
                .placed(in: frame)
                .zIndex(isDragged ? 1 : 0)
        }
        if isOver {
            let sum = state.result?.pips[0] ?? 0
            Text(tiles.isEmpty ? "Você bateu" : "Sua soma: \(sum)")
                .font(.system(size: 13, weight: .semibold))
                .fixedSize()
                .placed(in: tiles.isEmpty ? area : CGRect(x: start + width + 10, y: area.minY, width: note, height: area.height),
                        alignment: tiles.isEmpty ? .center : .leading)
        }
    }

    private func accessibilityValue(_ tile: DominoTile) -> String {
        guard isMyTurn else { return "" }
        if !state.canPlay(tile) { return "Não serve" }
        if hasChoice(tile) { return "Serve nas duas pontas" }
        return "Serve"
    }

    // MARK: Jogadas

    private func activate(_ tile: DominoTile) {
        guard isMyTurn, state.canPlay(tile) else { return }
        if hasChoice(tile) {
            selected = selected == tile ? nil : tile
            end = .right
            if selected != nil { AccessibilityNotification.Announcement("Escolha a ponta").post() }
        } else {
            playTile(tile, state.line.fits(tile, .right) ? .right : .left)
        }
    }

    /// Solta a peça arrastada na ponta mais próxima; abaixo da mesa, desiste.
    private func drop(_ tile: DominoTile, at location: CGPoint, screen: DominoScreenLayout, fit: DominoLayout.Fit, fold: CGFloat) {
        guard location.y < screen.table.maxY else { return }
        let point = CGPoint(x: location.x - screen.table.minX, y: location.y - screen.table.minY)
        func distance(_ side: DominoEnd) -> CGFloat {
            let slot = fit.rect(DominoLayout.slot(for: state.line, end: side, isDouble: tile.isDouble, fold: fold).frame)
            return hypot(slot.midX - point.x, slot.midY - point.y)
        }
        if let side = ends(of: tile).min(by: { distance($0) < distance($1) }) { playTile(tile, side) }
    }

    private func playTile(_ tile: DominoTile, _ side: DominoEnd) {
        isFocused = true
        act(.play(tile, side))
    }

    private func act(_ move: DominoRules.Move) {
        if play(move) { selected = nil }
    }

    // MARK: Teclado

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        switch press.key {
        case .leftArrow: arrow(-1)
        case .rightArrow: arrow(1)
        case .upArrow, .downArrow:
            guard selected != nil else { return .ignored }
            choose(end == .left ? .right : .left)
        case .escape:
            guard selected != nil else { return .ignored }
            selected = nil
        case .space, .return: return confirm()
        default:
            switch press.characters.lowercased() {
            case "c": if moves == [.draw] { act(.draw) }
            case "p": if moves == [.pass] { act(.pass) }
            default: return .ignored
            }
        }
        return .handled
    }

    private func confirm() -> KeyPress.Result {
        // Com a partida ganha, Return é do aviso do fim.
        guard state.winner == nil else { return .ignored }
        if state.phase == .over {
            if canAct { act(.nextRound) }
        } else if moves == [.draw] || moves == [.pass] {
            act(moves[0])
        } else if let selected {
            playTile(selected, end)
        } else if isMyTurn {
            if isCursorVisible, hand.indices.contains(cursor) { activate(hand[cursor]) } else { showCursor() }
        }
        return .handled
    }

    private func choose(_ side: DominoEnd) {
        end = side
        isCursorVisible = true
        let number = state.line.number(at: side).map { ", número \($0)" } ?? ""
        AccessibilityNotification.Announcement("Ponta \(side == .left ? "esquerda" : "direita")\(number)").post()
    }

    private func arrow(_ delta: Int) {
        guard isMyTurn else { return }
        if selected != nil { return choose(delta < 0 ? .left : .right) }
        guard isCursorVisible else { return showCursor() }
        cursor = min(max(cursor + delta, 0), hand.count - 1)
        announceCursor()
    }

    /// O primeiro toque só mostra o cursor, na primeira peça que serve.
    private func showCursor() {
        cursor = hand.firstIndex(where: state.canPlay) ?? 0
        isCursorVisible = true
        announceCursor()
    }

    private func announceCursor() {
        guard hand.indices.contains(cursor) else { return }
        let tile = hand[cursor]
        AccessibilityNotification.Announcement("\(tile.spokenName), \(accessibilityValue(tile).lowercased())").post()
    }

    private func announce() {
        if state.phase == .over {
            AccessibilityNotification.Announcement(state.summary).post()
        } else if let event = state.events.last, event.seat != 0, let notice = state.notice(of: event.seat) {
            AccessibilityNotification.Announcement("\(names.subject(event.seat)): \(notice.lowercased())").post()
        }
    }

    // MARK: Barra

    private var hint: String {
        if state.phase == .over { return state.summary }
        guard state.turn == 0 else {
            let mine = state.notice(of: 0).map { "Você \($0.lowercased()). " } ?? ""
            return "\(mine)\(names.turn(of: state.turn))."
        }
        if moves == [.draw] { return "Nada serve: compre do monte." }
        if moves == [.pass] { return "Nada serve: passe a vez." }
        if selected != nil { return "Em qual ponta?" }
        if state.line.isEmpty {
            guard let tile = state.openingTile else { return "Você abre a rodada com qualquer peça." }
            return "Você abre com a \(tile.isDouble ? "" : "peça ")\(tile.spokenName)."
        }
        return state.options.scoring == .ends ? "Sua vez. As pontas somam \(state.line.endsSum)." : "Sua vez."
    }

    private var bar: some View {
        HStack(spacing: 12) {
            Text(hint)
                .font(.system(size: 13, weight: state.phase == .over ? .semibold : .medium))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .multilineTextAlignment(.center)
            if state.phase == .over, state.winner == nil {
                Button("Próxima rodada") { act(.nextRound) }
                    .buttonStyle(.mainAction)
                    .disabled(!canAct)
                    .fixedSize()
                    .help("Próxima rodada (Return)")
            } else if moves == [.draw] {
                Button("Comprar") { act(.draw) }
                    .buttonStyle(.glassProminent)
                    .fixedSize()
                    .help("Comprar (C)")
            } else if moves == [.pass] {
                Button("Passar") { act(.pass) }
                    .buttonStyle(.glassProminent)
                    .fixedSize()
                    .help("Passar (P)")
            }
        }
    }
}
