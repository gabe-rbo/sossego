import SuiteCore
import SuiteUI
import SwiftUI
import VincoRules

/// A mesa com a folha. A dobra no ar vive aqui: só vira jogada ao soltar ou com Espaço.
struct VincoBoardView: View {
    let state: VincoState
    let hints: HintAssistant<VincoRules, VincoHint>
    let session: GameSession<VincoRules>
    let refuse: () -> Void

    /// A dobra que o ponteiro ou o teclado está mostrando.
    @State private var held: Fold?
    @State private var isDragging = false
    /// Depois de Esc, o resto do arrasto não vale mais.
    @State private var isCancelled = false
    @State private var shown = 0.0
    @State private var before: PaperStack?
    /// A dobra que o ponteiro soltou já estava desenhada: não se anima outra vez.
    @State private var wasDropped = false
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let column: CGFloat = 196

    var body: some View {
        GeometryReader { proxy in
            // A mesma conta de `.hints`: em janela larga a dica vai para a direita, e este painel usa a folga da esquerda.
            let isWide = proxy.size.width - 2 * (Self.column + 12) >= proxy.size.height * 1.2
            if isWide {
                table.hints(hints)
                    .overlay(alignment: .leading) {
                        // Encostado na mesa, não na beirada da janela.
                        panel(isWide: true).frame(width: Self.column)
                            .padding(.leading, max(0, (proxy.size.width - proxy.size.height) / 2 - Self.column - 24))
                    }
            } else {
                VStack(spacing: 10) {
                    panel(isWide: false).frame(height: 44)
                    table.hints(hints)
                }
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handle)
        .onAppear {
            isFocused = true
            shown = Double(state.trail.count)
        }
        .onChange(of: state) { old, new in follow(old, new) }
        .onChange(of: session.acceptsInput) { _, accepts in
            if !accepts { held = nil }
        }
        .onChange(of: hints.hint) { _, hint in
            if hint != nil { cancel() }
        }
    }

    private func follow(_ old: VincoState, _ new: VincoState) {
        held = nil
        if isDragging { isCancelled = true }
        let isNewFold = new.target == old.target && new.trail.count == old.trail.count + 1
        before = isNewFold ? old.stack : nil
        if isNewFold, !wasDropped, !reduceMotion {
            withAnimation(.smooth(duration: 0.38)) { shown = Double(new.trail.count) }
        } else {
            shown = Double(new.trail.count)
        }
        wasDropped = false
    }

    // MARK: Mesa

    private var table: some View {
        GeometryReader { proxy in
            let layout = VincoLayout(range: state.tableRange, fitting: proxy.size)
            VincoPaper(
                state: state, layout: layout, preview: preview, line: line, landing: held == nil ? hinted.flatMap(state.landing) : nil,
                shown: wasDropped ? Double(state.trail.count) : shown, before: before)
                .frame(width: layout.side, height: layout.side)
                .background(Theme.cell, in: .rect(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
                .contentShape(.rect)
                .gesture(drag(layout))
                .accessibilityElement()
                .accessibilityLabel("Folha de papel")
                .accessibilityValue(spoken)
                .accessibilityAction(named: "Avançar a reta") { move(1) }
                .accessibilityAction(named: "Recuar a reta") { move(-1) }
                .accessibilityAction(named: "Girar a reta") { rotate() }
                .accessibilityAction(named: "Trocar o lado que dobra") { swapSide() }
                .accessibilityAction(named: "Dobrar") { commit() }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var refusal: VincoState.Refusal? { held.flatMap(state.refusal) }
    private var hinted: Fold? { if case .fold(let fold)? = hints.hint?.move { fold } else { nil } }
    private var preview: Fold? { held != nil && refusal == nil ? held : nil }

    private var line: (crease: Crease, mark: VincoPainter.Mark)? {
        if let held { return (held.crease, refusal == nil ? .preview : .refused) }
        return hinted.map { ($0.crease, .hint) }
    }

    // MARK: Painel

    private func panel(isWide: Bool) -> some View {
        VStack(alignment: isWide ? .leading : .center, spacing: isWide ? 14 : 4) {
            if isWide {
                Text(goalTitle).font(.title3.weight(.semibold))
                counter(isWide: true)
            } else {
                HStack(spacing: 14) {
                    Text(goalTitle).font(.headline)
                    counter(isWide: false)
                }
                .lineLimit(1)
            }
            Text(message)
                .font(.callout)
                .foregroundStyle(refusal == nil ? Theme.quietInk : Theme.errorInk)
                .multilineTextAlignment(isWide ? .leading : .center)
                .lineLimit(isWide ? 5 : 1)
                .minimumScaleFactor(0.85)
                // O lugar é sempre o da frase mais comprida, para nada pular.
                .frame(height: isWide ? 84 : 18, alignment: isWide ? .topLeading : .center)
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: isWide ? .leading : .center)
    }

    private var goalTitle: String { state.goal == .shape ? "Fique no formato" : "Caiba dentro" }

    private var message: String {
        switch refusal {
        case .leavesTable: return "Assim o papel sairia da mesa."
        case .missesPaper: return "Esta reta não corta o papel."
        case nil: break
        }
        if held != nil { return isDragging ? "Solte para dobrar." : "Espaço dobra. R gira a reta, T troca o lado." }
        return state.goal == .shape ? "O papel deve cobrir o tracejado, sem sobra nem falta." : "Nada do papel pode ficar fora do tracejado."
    }

    private func counter(isWide: Bool) -> some View {
        let used = state.trail.count
        return HStack(spacing: 8) {
            if let limit = state.limit {
                HStack(spacing: 4) {
                    ForEach(0..<limit, id: \.self) { index in
                        Circle()
                            .fill(index < used ? Theme.ink : Color.clear)
                            .overlay { Circle().strokeBorder(Theme.ink, lineWidth: 1.5) }
                            .frame(width: 10, height: 10)
                    }
                }
                .accessibilityHidden(true)
                Text("\(used) de \(limit) dobras")
            } else {
                Text(quantity(used, "dobra", "dobras"))
            }
        }
        .font(.callout)
        .fixedSize()
    }

    private var spoken: String {
        let outside = state.paper.subtracting(state.target).area * 100 / max(1, state.paper.area)
        let covered = state.target.area - state.target.subtracting(state.paper).area
        var parts = ["\(outside)% do papel está fora do tracejado", "\(covered * 100 / max(1, state.target.area))% do tracejado está coberto"]
        if let held {
            parts.append("\(Self.name(held.crease)), levando \(held.movedName)")
            if refusal != nil { parts.append(message) }
        }
        return parts.joined(separator: ". ")
    }

    private static func name(_ crease: Crease) -> String {
        switch crease.axis {
        case .vertical: "Reta em pé"
        case .horizontal: "Reta deitada"
        case .rising: "Diagonal que sobe para a direita"
        case .falling: "Diagonal que desce para a direita"
        }
    }

    // MARK: Ponteiro

    private func drag(_ layout: VincoLayout) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard session.acceptsInput, !isCancelled else { return }
                if !isDragging {
                    isDragging = true
                    isFocused = true
                    held = nil
                }
                let (from, to) = (layout.place(at: value.startLocation), layout.place(at: value.location))
                held = Fold.carrying(fromX: from.x, fromY: from.y, toX: to.x, toY: to.y)
            }
            .onEnded { _ in
                if !isCancelled, let held {
                    if refusal == nil { wasDropped = true }
                    if !session.play(.fold(held)) {
                        wasDropped = false
                        refuse()
                    }
                }
                held = nil
                isDragging = false
                isCancelled = false
            }
    }

    private func cancel() {
        held = nil
        if isDragging { isCancelled = true }
    }

    // MARK: Teclado

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        switch press.key {
        // Para a direita e para baixo a reta avança; só a diagonal que desce avança para cima.
        case .rightArrow: move(1)
        case .leftArrow: move(-1)
        case .downArrow: move(held?.crease.axis == .falling ? -1 : 1)
        case .upArrow: move(held?.crease.axis == .falling ? 1 : -1)
        case .space, .return: if press.phase == .down { commit() }
        case .escape:
            guard held != nil else { return .ignored }
            cancel()
        default:
            guard press.phase == .down else { return .ignored }
            switch press.characters.lowercased() {
            case "r": rotate()
            case "t": swapSide()
            case "h": hints.request()
            default: return .ignored
            }
        }
        return .handled
    }

    private var canAim: Bool { session.acceptsInput && !isDragging }

    private func aim(_ axis: Crease.Axis, movesLow: Bool) -> Fold? {
        let offsets = state.offsets(of: axis)
        return offsets.isEmpty ? nil : Fold(Crease(axis, offsets[offsets.count / 2]), movesLow: movesLow)
    }

    /// A reta que aparece com a primeira tecla, no meio do papel.
    private var firstAim: Fold? { Crease.Axis.allCases.lazy.compactMap { aim($0, movesLow: true) }.first }

    private func move(_ step: Int) {
        guard canAim else { return }
        guard let fold = held else { return aimFirst() }
        let offset = fold.crease.offset + step
        if state.offsets(of: fold.crease.axis).contains(offset) { held = Fold(Crease(fold.crease.axis, offset), movesLow: fold.movesLow) }
    }

    private func aimFirst() {
        held = hinted ?? firstAim
        if hinted != nil { hints.clear() }
    }

    private func rotate() {
        guard canAim else { return }
        guard let fold = held else { return aimFirst() }
        // Um quarto de volta por vez, no sentido do relógio, pulando direções que não cortam mais o papel.
        let order: [Crease.Axis] = [.vertical, .rising, .horizontal, .falling], place = order.firstIndex(of: fold.crease.axis)!
        held = (1...4).lazy.compactMap { aim(order[(place + $0) % 4], movesLow: fold.movesLow) }.first
    }

    private func swapSide() {
        guard canAim else { return }
        guard let fold = held else { return aimFirst() }
        held = Fold(fold.crease, movesLow: !fold.movesLow)
    }

    private func commit() {
        guard canAim else { return }
        guard let fold = held else { return aimFirst() }
        if !session.play(.fold(fold)) { refuse() }
    }
}
