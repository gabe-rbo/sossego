import SuiteCore
import SuiteUI
import SwiftUI
import VeredasRules

/// Paisagem, painel e teclado.
struct VeredasTableView: View {
    let state: VeredasRules.State
    /// O jogador da vez é uma pessoa e pode agir.
    let canPlay: Bool
    let play: (VeredasMove) -> Bool

    @State private var draft: VeredasDraft?
    @State private var view = VeredasZoom()
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 14) {
            VeredasBoard(state: state, canPlay: canPlay, draft: $draft, view: $view, place: place)
            VeredasPanel(state: state, canPlay: canPlay, draft: $draft, view: $view, turn: turn, confirm: confirm)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(phases: .down, action: handleKey)
        .onChange(of: state.land.tiles.count) { draft = nil }
        .onChange(of: state.news) { _, news in
            if let news { AccessibilityNotification.Announcement(news).post() }
        }
    }

    // MARK: Jogada

    /// Encaixa a peça na casa; na casa em que ela já está, gira.
    private func place(_ point: GridPoint) {
        isFocused = true
        guard canPlay else { return }
        if draft?.point == point { return turn() }
        if let next = VeredasDraft(at: point, near: draft?.rotation ?? 0, in: state) { draft = next }
    }

    private func turn() {
        guard canPlay else { return }
        draft?.turn(in: state)
        announce()
    }

    private func confirm() {
        guard canPlay, let draft, play(draft.move) else { return }
        self.draft = nil
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]), state.current != nil else { return .ignored }
        switch press.key {
        case .upArrow: step(-1, 0)
        case .downArrow: step(1, 0)
        case .leftArrow: step(0, -1)
        case .rightArrow: step(0, 1)
        case .return:
            guard draft != nil else { return .ignored }
            confirm()
        case .escape:
            guard draft != nil else { return .ignored }
            draft = nil
        case .space: turn()
        default:
            if let number = Int(press.characters), canPlay, let draft {
                if draft.claims.indices.contains(number - 1) { self.draft?.toggle(draft.claims[number - 1]) }
                return .handled
            }
            switch press.characters.lowercased() {
            case "r": turn()
            case "b":
                guard canPlay, state.options.hasHummingbird else { return .ignored }
                draft?.toggleBird()
            case "+", "=": view.zoom(by: 1.3)
            case "-": view.zoom(by: 1 / 1.3)
            default: return .ignored
            }
        }
        return .handled
    }

    /// Leva a peça à casa livre mais próxima naquela direção.
    private func step(_ rows: Int, _ columns: Int) {
        guard canPlay, let kind = state.current else { return }
        let places = state.land.places(for: kind).map(\.point)
        let start = draft?.point ?? state.land.tiles.last!.point
        func cost(_ point: GridPoint) -> Int? {
            let (down, across) = (point.row - start.row, point.column - start.column)
            let along = down * rows + across * columns
            let aside = abs(down * columns) + abs(across * rows)
            return along > 0 ? along + aside * 2 : nil
        }
        let ahead = places.compactMap { point in cost(point).map { (point, $0) } }.min { $0.1 < $1.1 }?.0
        // O primeiro toque sempre mostra a peça em algum lugar.
        let nearest = places.min { distance($0, start) < distance($1, start) }
        guard let point = ahead ?? (draft == nil ? nearest : nil) else { return }
        draft = VeredasDraft(at: point, near: draft?.rotation ?? 0, in: state)
        announce()
    }

    private func distance(_ a: GridPoint, _ b: GridPoint) -> Int { abs(a.row - b.row) + abs(a.column - b.column) }

    private func announce() {
        guard let draft, let kind = state.current else { return }
        let claims = draft.claims.enumerated().map { "\($0 + 1), \(Tile.all[kind].segments[$1].landmark.name)" }
        let bird = draft.landing.map { "O beija-flor pode pousar: \(Tile.all[kind].segments[$0].landmark.name). " }
            ?? draft.returning.map { "Chamar o beija-flor vale \(points($0)). " } ?? ""
        AccessibilityNotification.Announcement(
            bird + "Linha \(draft.point.row), coluna \(draft.point.column), giro \(draft.rotation + 1). Bandeirinhas: "
                + (claims.isEmpty ? "nenhuma" : claims.joined(separator: "; "))).post()
    }
}
