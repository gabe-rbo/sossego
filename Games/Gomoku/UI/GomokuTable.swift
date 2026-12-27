import GomokuRules
import SuiteCore
import SuiteUI
import SwiftUI

/// O tabuleiro e, quando a janela é larga, o painel ao lado. Com pouco espaço, a troca de cores usa uma barra embaixo.
struct GomokuTable: View {
    let state: GomokuState
    let session: GameSession<GomokuRules>

    private static let panel: CGFloat = 230
    private static let gap: CGFloat = 24
    private static let bar: CGFloat = 46

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let isWide = size.width - Self.panel - Self.gap >= min(size.height, 400)
            let hasBar = !isWide && state.opening == .swap
            let length = min(isWide ? size.width - Self.panel - Self.gap : size.width,
                             hasBar ? size.height - Self.bar - 8 : size.height)
            // As coordenadas pedem ao menos treze pontos de cada lado.
            let cell = max(8, min(64, min(length / 16, (length - 26) / 15).rounded(.down)))
            let margin = max(13, (cell / 2).rounded(.down))
            let board = GomokuBoardView(state: state, session: session, cell: cell, margin: margin)
            Group {
                if isWide {
                    HStack(alignment: .top, spacing: Self.gap) {
                        board
                        GomokuSidePanel(state: state, session: session)
                            .frame(width: Self.panel, height: max(cell * 15 + 2 * margin, min(size.height, 420)))
                    }
                } else {
                    VStack(spacing: 8) {
                        board
                        if hasBar { GomokuBar(state: state, session: session).frame(height: Self.bar) }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Os textos e os botões da abertura com troca.
@MainActor private struct GomokuChoice {
    let state: GomokuState
    let session: GameSession<GomokuRules>

    /// A pessoa escolhe agora.
    var isActive: Bool {
        guard case .choosing = state.phase else { return false }
        return session.acceptsInput && state.seatToMove != state.computerSeat
    }

    private var canExtend: Bool { state.phase == .choosing(canExtend: true) }

    @ViewBuilder var buttons: some View {
        Button("Pretas") { session.play(.take(.black)) }.keyboardShortcut("p", modifiers: [])
            .help("Ficar com as pretas (P). As brancas jogam agora.")
        Button("Brancas") { session.play(.take(.white)) }.keyboardShortcut("b", modifiers: [])
            .help("Ficar com as brancas (B) e jogar agora.")
        if canExtend {
            Button("Pôr mais duas") { session.play(.extend) }.keyboardShortcut("d", modifiers: [])
                .help("Pôr mais duas pedras (D) e deixar a escolha para o outro.")
        }
    }
}

private struct GomokuBar: View {
    let state: GomokuState
    let session: GameSession<GomokuRules>

    var body: some View {
        let choice = GomokuChoice(state: state, session: session)
        HStack(spacing: 10) {
            if choice.isActive {
                Text("Escolha:").font(.headline)
                choice.buttons.fixedSize()
            } else {
                Text(GomokuText.opening(state) ?? GomokuText.roles(state)).font(.callout).foregroundStyle(Theme.quietInk)
                    .multilineTextAlignment(.center)
            }
        }
        .controlSize(.large)
        .frame(maxWidth: .infinity)
    }
}

@MainActor enum GomokuText {
    /// Como chamar um lugar no meio de uma frase.
    static func seat(_ seat: Seat, _ state: GomokuState) -> String {
        if state.computerSeat == nil { return seat.index == 0 ? "Jogador 1" : "Jogador 2" }
        return seat == state.humanSeat ? "Você" : RoomNames.opponent ?? "O computador"
    }

    /// O que está acontecendo na abertura com troca, ou `nil` depois dela.
    static func opening(_ state: GomokuState) -> String? {
        guard let seat = state.seatToMove else { return nil }
        switch state.phase {
        case .placing(let left):
            return "\(Self.seat(seat, state)) põe \(left == 1 ? "a última pedra" : "mais \(left) pedras") da abertura"
        case .choosing: return "\(Self.seat(seat, state)) escolhe a cor"
        case .playing: return nil
        }
    }

    static func roles(_ state: GomokuState) -> String {
        "Pretas: \(seat(state.seat(of: .black), state)) · Brancas: \(seat(state.seat(of: .white), state))"
    }
}

/// Quem joga com qual cor e a lista de jogadas.
private struct GomokuSidePanel: View {
    let state: GomokuState
    let session: GameSession<GomokuRules>

    var body: some View {
        // Quem está jogando contra o computador fica embaixo.
        let bottom = state.computerSeat == nil ? Seat(0) : state.humanSeat
        let choice = GomokuChoice(state: state, session: session)
        VStack(alignment: .leading, spacing: 10) {
            player(Seat(1 - bottom.index))
            player(bottom)
            if let opening = GomokuText.opening(state) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(opening).font(.callout).fixedSize(horizontal: false, vertical: true)
                    if choice.isActive {
                        VStack(alignment: .leading, spacing: 8) { choice.buttons }.controlSize(.large)
                    }
                }
                .padding(.horizontal, 10)
            }
            Divider()
            moves
        }
    }

    private func player(_ seat: Seat) -> some View {
        let isTurn = state.seatToMove == seat
        let color = state.color(of: seat)
        let name = state.opponent.level.map { seat == state.humanSeat ? "Você" : RoomNames.opponent ?? $0.name } ?? GomokuText.seat(seat, state)
        return HStack(spacing: 10) {
            Group {
                if let color {
                    GomokuStoneView(color: color)
                } else {
                    Circle().strokeBorder(Theme.quietInk, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])).padding(3)
                }
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.headline).lineLimit(1)
                Text(color?.name ?? "Cor a escolher").font(.callout).foregroundStyle(Theme.quietInk)
            }
            Spacer(minLength: 4)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Theme.selection.opacity(isTurn ? 0.16 : 0), in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.selection.opacity(isTurn ? 0.9 : 0), lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            ([name, color?.name ?? "cor a escolher", isTurn ? "joga agora" : nil] as [String?]).compactMap(\.self).joined(separator: ", "))
    }

    private var moves: some View {
        // Só as pedras: a escolha de cor já aparece nos nomes.
        let list: [String] = session.match.map { match in
            match.entries.prefix(match.cursor).compactMap {
                if case .place(let point) = $0.move { GomokuStyle.name(point) } else { nil }
            }
        } ?? []
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    if list.isEmpty { Text("Nenhuma pedra ainda").foregroundStyle(Theme.quietInk) }
                    ForEach(0..<(list.count + 1) / 2, id: \.self) { row in
                        HStack(spacing: 8) {
                            Text("\(row + 1).").foregroundStyle(Theme.quietInk).frame(width: 32, alignment: .trailing)
                            ForEach([2 * row, 2 * row + 1], id: \.self) { index in
                                Text(index < list.count ? list[index] : "")
                                    .fontWeight(index == list.count - 1 ? .semibold : .regular)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .font(.body.monospacedDigit())
            }
            .onChange(of: list.count, initial: true) {
                if !list.isEmpty { proxy.scrollTo((list.count - 1) / 2, anchor: .bottom) }
            }
        }
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Jogadas")
    }
}
