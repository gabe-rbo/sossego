import MahjongRules
import SuiteCore
import SuiteUI
import SwiftUI

/// A mesa: as peças, o teclado e a linha que diz o que há para fazer.
struct MahjongBoard: View {
    let state: MahjongRules.State
    let canAct: Bool
    let hint: MahjongRules.Hint?
    let play: (MahjongRules.Move) -> Void
    let askHint: () -> Void
    let undo: (() -> Void)?
    let sound: (Cue) -> Void

    @State private var selection: Int?
    @State private var cursor: Int?
    @State private var showsCursor = false
    @State private var isBlockedNotice = false
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { proxy in
                let metrics = MahjongMetrics(spots: state.options.layout.spots, fitting: proxy.size)
                Canvas { context, _ in draw(metrics, &context) }
                    .contentShape(Rectangle())
                    .onTapGesture { location in click(at: location, metrics) }
                    .accessibilityLabel("Mesa de peças")
                    .accessibilityChildren { accessibleTiles(metrics) }
            }
            strip
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: [.down, .repeat], action: handle)
        .onAppear { isFocused = true }
        .onChange(of: state) {
            selection = nil
            isBlockedNotice = false
            if let at = cursor, !state.isFree(at) { cursor = MahjongRules.nearestFreeTile(to: at, in: state) }
        }
    }

    // MARK: Desenho

    private func draw(_ metrics: MahjongMetrics, _ context: inout GraphicsContext) {
        let free = Set(state.freeTiles)
        let layers = (metrics.spots.map(\.z).max() ?? 0) + 1
        for layer in 0..<layers {
            let tiles = metrics.order.filter { metrics.spots[$0].z == layer && state.faces[$0] != nil }
            // A sombra da camada cai nas de baixo, o que mostra a altura.
            if layer > 0 { MahjongPaint.shadow(under: tiles, metrics, context: &context) }
            for index in tiles {
                let look: MahjongLook = index == selection ? .selected : hint?.tiles.contains(index) == true ? .hinted
                    : free.contains(index) ? .free : .blocked
                MahjongPaint.draw(face: state.faces[index]!, in: metrics.face(index), depth: metrics.depth, look: look, context: &context)
            }
        }
        for index in hint?.tiles ?? [] where state.faces[index] != nil {
            MahjongPaint.outline(metrics.face(index), dashed: true, color: MahjongPaint.edge, context: &context)
        }
        if let selection, state.faces[selection] != nil {
            MahjongPaint.outline(metrics.face(selection), context: &context)
        }
        if showsCursor, let cursor, state.faces[cursor] != nil {
            let rect = metrics.face(cursor)
            MahjongPaint.outline(rect.insetBy(dx: -2, dy: -2), color: Theme.error, context: &context)
        }
    }

    private func accessibleTiles(_ metrics: MahjongMetrics) -> some View {
        ForEach(state.freeTiles, id: \.self) { index in
            let rect = metrics.face(index)
            Rectangle()
                .frame(width: rect.width, height: rect.height)
                .accessibilityLabel(label(index))
                .accessibilityAddTraits(index == selection ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { choose(index) }
                // Por último: `position` ocupa a área toda, e o quadro do VoiceOver seria o da mesa.
                .position(x: rect.midX, y: rect.midY)
        }
    }

    private func label(_ index: Int) -> String {
        let spot = state.options.layout.spots[index]
        let name = state.faces[index].map { MahjongRules.faceName($0) } ?? ""
        return "\(name), camada \(spot.z + 1), linha \(spot.y / 2 + 1), coluna \(spot.x / 2 + 1)"
    }

    // MARK: Linha de baixo

    private var strip: some View {
        ZStack {
            if let hint {
                message(hint.explanation)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .glassEffect(.regular, in: .capsule)
            } else if isStuck {
                HStack(spacing: 12) {
                    message("Não há mais pares livres. Desfaça para tentar outro caminho.")
                    if let undo { Button("Desfazer", action: undo).buttonStyle(.glass).fixedSize() }
                }
            } else if isBlockedNotice {
                message("Essa peça está presa: precisa estar sem nada em cima e com um lado aberto.")
            } else if state.remaining > 0 {
                // Com a mesa limpa, quem fala é o aviso de vitória.
                message(freePairs == 1 ? "1 par livre" : "\(freePairs) pares livres")
            }
        }
        // Altura fixa: a mensagem não muda o tamanho das peças.
        .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48)
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(Theme.ink)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.9)
    }

    private var freePairs: Int {
        Dictionary(grouping: state.freeTiles) { state.faces[$0]! }.values.reduce(0) { $0 + $1.count / 2 }
    }

    private var isStuck: Bool { state.remaining > 0 && freePairs == 0 }

    // MARK: Ações

    private func click(at location: CGPoint, _ metrics: MahjongMetrics) {
        isFocused = true
        showsCursor = false
        guard let index = metrics.tile(at: location, present: { state.faces[$0] != nil }) else {
            selection = nil
            isBlockedNotice = false
            return
        }
        cursor = index
        choose(index)
    }

    /// O mesmo para o clique, o teclado e o VoiceOver.
    private func choose(_ index: Int) {
        guard canAct else { return }
        guard state.isFree(index) else {
            isBlockedNotice = true
            return sound(.refuse)
        }
        isBlockedNotice = false
        if selection == index {
            selection = nil
            sound(.lift)
        } else if let first = selection, state.faces[first] == state.faces[index] {
            selection = nil
            play(.remove(first, index))
        } else {
            selection = index
            sound(.select)
        }
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        let directions: [KeyEquivalent: GridDirection] = [.leftArrow: .left, .rightArrow: .right, .upArrow: .up, .downArrow: .down]
        if let direction = directions[press.key] {
            if showsCursor, let at = cursor, state.isFree(at) {
                cursor = MahjongRules.freeTile(from: at, toward: direction, in: state)
            } else {
                cursor = cursor.flatMap { state.isFree($0) ? $0 : nil } ?? state.freeTiles.first
                showsCursor = true
            }
            if let cursor { AccessibilityNotification.Announcement(label(cursor)).post() }
            return .handled
        }
        // Só as setas repetem: segurar uma tecla não joga várias vezes.
        if press.phase == .repeat { return .handled }
        switch press.key {
        case .space, .return:
            guard showsCursor, let cursor else { return .ignored }
            choose(cursor)
        case .escape:
            guard selection != nil else { return .ignored }
            selection = nil
        case "h":
            askHint()
        default:
            return .ignored
        }
        return .handled
    }
}
