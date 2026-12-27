import AppKit
import DefenseKit
import QuintalRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O quintal com as barras: desenho, mouse e teclado.
///
/// Este `body` não lê a partida, para não ser refeito a cada quadro. Quem lê é cada `Live`: o desenho muda
/// sempre, e as barras só quando um dos seus valores muda.
struct QuintalBoard: View {
    let session: RealtimeSession<QuintalRules>

    /// A posição no momento de uma ação do jogador. O tabuleiro só existe enquanto há partida.
    private var state: QuintalState { session.run!.state }

    @State private var sprites = SpriteBook()
    @State private var routes = RouteBook()
    /// Tipo que o próximo clique constrói.
    @State private var building: TowerKind?
    @State private var lastBuilt = TowerKind.slingshot
    @State private var selection: Int?
    /// Canto do bloco sob o ponteiro ou escolhido pelas setas.
    @State private var corner = GridPoint(8, 11)
    /// Casa sob o ponteiro. O bloco de `corner` fica centrado nele e pode começar na torre vizinha.
    @State private var pointed: GridPoint?
    /// O ponteiro está no campo, ou as setas foram usadas.
    @State private var isAiming = false
    @State private var usesKeys = false
    /// Este arraste já construiu alguma torre.
    @State private var hasBuiltInDrag = false
    @FocusState private var isFocused: Bool
    @Environment(\.displayScale) private var displayScale

    private static let bars: CGFloat = 34 + 60 + 18

    var body: some View {
        GeometryReader { proxy in
            let unit = max(8, floor(min(proxy.size.width / Layout.columns,
                                        (proxy.size.height - Self.bars) / Layout.rows) * 4) / 4)
            let size = CGSize(width: unit * Layout.columns, height: unit * Layout.rows)
            VStack(spacing: 9) {
                Live(session: session) { state, _ in
                    TopBar(values: TopValues(state)) { send(.callWave) }.equatable()
                }
                ZStack(alignment: .topLeading) {
                    Live(session: session) { state, _ in
                        YardScenery(yard: state.options.yard, crossings: state.options.difficulty.crossings, unit: unit).equatable()
                    }
                    Live(session: session) { state, _ in TowerBeds(state.towers, unit: unit).equatable() }
                    canvas(unit: unit)
                }
                .frame(width: size.width, height: size.height)
                Live(session: session) { state, _ in
                    ShopBar(values: ShopValues(state, building: building, selection: selection),
                            choose: choose, upgrade: upgrade, retarget: retarget, sell: sell).equatable()
                }
            }
            .frame(width: max(size.width, min(proxy.size.width, 520)))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handle)
        .onAppear { isFocused = true }
        .onChange(of: session.isPaused) { Task { isFocused = true } }
        .onChange(of: session.isPreparing) {
            (building, selection, isAiming, usesKeys) = (nil, nil, false, false)
            pointed = nil
            Task { isFocused = true }
        }
    }

    // MARK: Campo

    private func canvas(unit: CGFloat) -> some View {
        Live(session: session) { state, progress in
            let ghost = building.flatMap { kind in
                isAiming ? FieldDrawing.Ghost(kind: kind, corner: corner, refusal: state.refusal(kind, at: corner)) : nil
            }
            let drawing = FieldDrawing(
                state: state, isPaused: session.isPaused, ahead: session.isRunning ? progress : 0, unit: unit, sprites: sprites, routeBook: routes,
                ghost: session.status.isFinished ? nil : ghost, selection: selection,
                cursor: building == nil && usesKeys ? corner : nil)
            Canvas { context, _ in
                MainActor.assumeIsolated {
                    sprites.prepare(unit: unit, scale: displayScale)
                    drawing.draw(context)
                }
            }
        }
        .clipShape(.rect(cornerRadius: unit * 0.6))
        .contentShape(.rect)
        .onContinuousHover { phase in
            switch phase {
            case .active(let location): aim(at: location, unit)
            case .ended:
                pointed = nil
                if !usesKeys, isAiming { isAiming = false }
            }
        }
        .gesture(DragGesture(minimumDistance: 0).onChanged { drag($0.location, unit) }.onEnded { release($0.location, unit) })
        .overlay { RightClick { cancel() } }
        .accessibilityHidden(true)
        .overlay {
            Live(session: session) { state, _ in FieldLabel(label: label(state), value: describe(state)).equatable() }
        }
    }

    private func label(_ state: QuintalState) -> String {
        "\(state.options.yard.name): onda \(state.wave), \(quantity(state.lives, "vida", "vidas")), \(quantity(state.gold, "moeda", "moedas")), "
            + "\(quantity(state.critters.count, "bicho", "bichos")) no campo, \(quantity(state.towers.count, "torre", "torres"))"
    }

    private func describe(_ state: QuintalState) -> String {
        let place = "Linha \(corner.row + 1), coluna \(corner.column + 1)"
        if let building { return "\(place): \(state.refusal(building, at: corner)?.message ?? "cabe \(building.name)")" }
        guard let tower = tower(at: corner, state) else { return "\(place): livre" }
        return "\(place): \(tower.kind.name), nível \(tower.level)"
    }

    /// O bloco de duas por duas casas com o meio mais perto do ponteiro.
    private func corner(at location: CGPoint, _ unit: CGFloat) -> GridPoint {
        let row = Int((location.y / unit - Layout.fence - 1).rounded()), column = Int((location.x / unit - Layout.fence - 1).rounded())
        return GridPoint(min(max(row, 0), Field.rows - 2), min(max(column, 0), Field.columns - 2))
    }

    private func cell(at location: CGPoint, _ unit: CGFloat) -> GridPoint {
        GridPoint(Int((location.y / unit - Layout.fence).rounded(.down)), Int((location.x / unit - Layout.fence).rounded(.down)))
    }

    private func tower(at point: GridPoint, _ state: QuintalState) -> Tower? {
        state.towers.first { (0...1).contains(point.row - $0.corner.row) && (0...1).contains(point.column - $0.corner.column) }
    }

    private func aim(at location: CGPoint, _ unit: CGFloat) {
        let new = corner(at: location, unit)
        // Só escreve quando muda de casa: cada escrita refaz a tela.
        if new != corner { corner = new }
        let cell = cell(at: location, unit)
        if cell != pointed { pointed = cell }
        if !isAiming { isAiming = true }
        if usesKeys { usesKeys = false }
    }

    /// Apertar ou arrastar constrói em cada lugar em que a torre cabe.
    private func drag(_ location: CGPoint, _ unit: CGFloat) {
        guard session.run != nil else { return }
        aim(at: location, unit)
        guard let building, state.refusal(building, at: corner) == nil, send(.build(building, corner)) else { return }
        hasBuiltInDrag = true
        lastBuilt = building
    }

    private func release(_ location: CGPoint, _ unit: CGFloat) {
        isFocused = true
        defer { hasBuiltInDrag = false }
        guard session.run != nil, !hasBuiltInDrag else { return }
        let chosen = tower(at: cell(at: location, unit), state)?.id
        if building != nil {
            // Clicar em uma torre pronta a escolhe, mesmo no meio da construção.
            if chosen != nil { (building, selection) = (nil, chosen) }
        } else {
            selection = chosen == selection ? nil : chosen
        }
    }

    // MARK: Ações

    @discardableResult private func send(_ input: QuintalInput) -> Bool { session.send(input) }

    private func choose(_ kind: TowerKind) {
        isFocused = true
        selection = nil
        building = building == kind ? nil : kind
    }

    private func cancel() { (building, selection) = (nil, nil) }

    /// A torre escolhida, ou a que está sob o cursor das setas ou sob o ponteiro.
    private var focus: Tower? {
        selection.flatMap { state.tower($0) } ?? (usesKeys ? corner : pointed).flatMap { tower(at: $0, state) }
    }

    private func upgrade() {
        isFocused = true
        if let focus { send(.upgrade(focus.id)) }
    }

    private func retarget() {
        isFocused = true
        guard let focus else { return }
        let all = Targeting.allCases
        send(.setTargeting(focus.id, all[(all.firstIndex(of: focus.targeting)! + 1) % all.count]))
    }

    private func sell() {
        isFocused = true
        guard let focus else { return }
        send(.sell(focus.id))
        selection = nil
    }

    // MARK: Teclado

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]), session.run != nil,
              !session.status.isFinished else { return .ignored }
        switch press.key {
        case .leftArrow: move(0, -1)
        case .rightArrow: move(0, 1)
        case .upArrow: move(-1, 0)
        case .downArrow: move(1, 0)
        case .escape:
            guard building != nil || selection != nil else { return .ignored }
            cancel()
        case .return, .space: confirm()
        case .delete, .deleteForward: sell()
        default:
            guard press.phase == .down else { return .ignored }
            switch press.characters.lowercased() {
            case "n": send(.callWave)
            case "u": upgrade()
            case "t": retarget()
            case "x": sell()
            case let digit where Int(digit).map({ (1...TowerKind.allCases.count).contains($0) }) == true:
                choose(TowerKind.allCases[Int(digit)! - 1])
                if building != nil { (isAiming, usesKeys) = (true, true) }
            default: return .ignored
            }
        }
        return .handled
    }

    /// Uma casa por vez. Fora da construção, pula o resto da torre em que já está.
    private func move(_ rows: Int, _ columns: Int) {
        let old = building == nil ? tower(at: corner, state)?.id : nil
        var new = corner
        for _ in 0..<(old == nil ? 1 : 2) {
            new = GridPoint(min(max(new.row + rows, 0), Field.rows - 2), min(max(new.column + columns, 0), Field.columns - 2))
            if tower(at: new, state)?.id != old { break }
        }
        (corner, isAiming, usesKeys) = (new, true, true)
        if building == nil { selection = tower(at: new, state)?.id }
    }

    /// Constrói no cursor, melhora a torre sob ele ou pega de novo a última torre construída.
    private func confirm() {
        if let building, isAiming {
            if send(.build(building, corner)) { lastBuilt = building }
        } else if focus != nil {
            upgrade()
        } else {
            (building, isAiming, usesKeys) = (lastBuilt, true, true)
        }
    }
}

/// A parte da tela que acompanha a partida quadro a quadro.
private struct Live<Content: View>: View {
    let session: RealtimeSession<QuintalRules>
    @ViewBuilder let content: (QuintalState, Double) -> Content

    var body: some View {
        if let run = session.run { content(run.state, run.progress) }
    }
}

/// O campo para leitores de tela, refeito só quando o texto muda.
private struct FieldLabel: View, Equatable {
    let label: String
    let value: String

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(value)
    }
}

/// Recebe só o botão direito; todo o resto passa para a view de baixo.
private struct RightClick: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { view.action = action }

    final class Catcher: NSView {
        var action: (() -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? {
            NSApp.currentEvent?.type == .rightMouseDown ? super.hitTest(point) : nil
        }

        override func rightMouseDown(with event: NSEvent) { action?() }
    }
}
