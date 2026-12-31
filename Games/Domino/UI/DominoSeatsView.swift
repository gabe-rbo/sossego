import DominoRules
import SuiteUI
import SwiftUI

/// O placar, os outros jogadores e o monte. Só mostra o que está à vista na mesa: as mãos alheias abrem no
/// fim da rodada.
struct DominoSeatsView: View {
    let state: DominoState
    let screen: DominoScreenLayout
    let canDraw: Bool
    let draw: () -> Void

    private var names: DominoNames { DominoNames(state.options) }
    private var isDuel: Bool { state.options.table == .duel }
    private var isOver: Bool { state.phase == .over }
    private static let scoreWidth: CGFloat = 142

    var body: some View {
        ZStack(alignment: .topLeading) {
            score
            if isDuel {
                topSeat(1)
                stock
            } else {
                sideSeat(1, in: screen.right)
                topSeat(2)
                sideSeat(3, in: screen.left)
            }
        }
    }

    private var score: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(names.scores(state.scores))
                .font(.system(size: 13, weight: .bold, design: .rounded))
            Text("até \(state.options.target) · rodada \(state.roundNumber)")
                .font(.system(size: 11))
                .foregroundStyle(Theme.quietInk)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.92)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Placar: \(spokenScores). "
            + "Partida até \(state.options.target). Rodada \(state.roundNumber).")
        .placed(in: CGRect(x: 0, y: 0, width: Self.scoreWidth, height: screen.top.height), alignment: .topLeading)
    }

    private var spokenScores: String {
        state.scores.indices.map { "\(names.team($0)) \(state.scores[$0])" }.joined(separator: ", ")
    }

    // MARK: Lugares

    /// O nome não pode ser `badge`: com ele, `badge(seat)` pode virar o modificador do SwiftUI, e a tela
    /// passaria a conter a si mesma sem fim.
    private func seatBadge(_ seat: Int) -> some View {
        let isTurn = !isOver && state.turn == seat
        return PersonName(names.seat(seat))
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(isTurn ? Theme.cell : .clear, in: .capsule)
            .overlay(Capsule().strokeBorder(isTurn ? Theme.selection : .clear, lineWidth: 2))
    }

    private func count(_ seat: Int) -> String {
        guard isOver else { return tileCount(state.hands[seat].count) }
        return state.hands[seat].isEmpty ? "bateu" : "soma \(state.result?.pips[seat] ?? 0)"
    }

    /// Os pontos de um adversário, quando cada um marca para si.
    private func soloScore(_ seat: Int) -> String? {
        state.options.table == .solo ? "\(state.scores[seat]) pts" : nil
    }

    @ViewBuilder private func notice(_ seat: Int) -> some View {
        if !isOver, let text = state.notice(of: seat) {
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.onBlock)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Theme.block, in: .capsule)
                .fixedSize()
        }
    }

    private func label(_ seat: Int) -> String {
        var text = "\(names.seat(seat)), \(count(seat))"
        if state.options.table == .solo { text += ", \(points(state.scores[seat]))" }
        if isOver {
            let tiles = state.hands[seat]
            if !tiles.isEmpty { text += ": " + tiles.map(\.spokenName).joined(separator: ", ") }
        } else {
            if state.turn == seat { text += ", é a vez" }
            if let notice = state.notice(of: seat) { text += ". \(notice)" }
        }
        return text
    }

    /// As peças de um lugar: verso enquanto a rodada corre.
    @ViewBuilder private func piece(_ seat: Int, _ index: Int, isVertical: Bool, short: CGFloat) -> some View {
        if isOver {
            let tile = state.hands[seat][index]
            DominoTileView(first: tile.low, second: tile.high, isVertical: isVertical, short: short)
        } else {
            DominoBackView(isVertical: isVertical, short: short)
        }
    }

    private func topSeat(_ seat: Int) -> some View {
        let total = state.hands[seat].count
        let small = screen.small
        // Aberta, a mão não pode se sobrepor: encolhe e, se preciso, usa a largura à direita do placar.
        let free = screen.top.width - 2 * Self.scoreWidth
        let isWide = isOver && CGFloat(total) * (small + 3) > free
        let space = isWide ? screen.top.width - Self.scoreWidth : free
        let short = isOver ? min(small, space / CGFloat(max(1, total)) - 2) : small
        let step = min(short + 3, (space - short) / CGFloat(max(1, total - 1)))
        let width = step * CGFloat(max(0, total - 1)) + short
        let start = (isWide ? Self.scoreWidth : (screen.top.width - space) / 2) + (space - width) / 2
        // Em janela estreita, "Computador · Comprou 5" centrado encostaria no placar.
        let inset = isDuel && screen.top.width < 2 * Self.scoreWidth + 280 ? Self.scoreWidth : 0
        // Com quatro à mesa o nome fica no centro e, se for comprido, encolhe antes de chegar ao placar.
        let side = isDuel ? 0 : Self.scoreWidth
        return ZStack(alignment: .topLeading) {
            HStack(spacing: 6) {
                seatBadge(seat)
                Text([count(seat), soloScore(seat)].compactMap { $0 }.joined(separator: " · "))
                    .font(.system(size: 11)).foregroundStyle(Theme.quietInk)
                    .fixedSize()
                notice(seat)
            }
            .placed(in: CGRect(
                x: inset + side, y: 0, width: screen.top.width - inset - 2 * side, height: DominoScreenLayout.badgeHeight))
            ForEach(0..<total, id: \.self) { index in
                piece(seat, index, isVertical: true, short: short)
                    .offset(x: start + CGFloat(index) * step, y: DominoScreenLayout.badgeHeight + 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label(seat))
    }

    private func sideSeat(_ seat: Int, in frame: CGRect) -> some View {
        let total = state.hands[seat].count
        let header: CGFloat = 60
        let short = screen.small
        let step = min(short + 3, (frame.height - header - short) / CGFloat(max(1, total - 1)))
        return ZStack(alignment: .topLeading) {
            // A margem da mesa ainda dá um pouco de cada lado.
            seatBadge(seat)
                .frame(width: frame.width + 20)
                .position(x: frame.midX, y: frame.minY + 10)
            // As peças viradas já dizem quantas são: cada um por si, a linha é dos pontos.
            Text(isOver ? count(seat) : soloScore(seat) ?? count(seat))
                .font(.system(size: 11))
                .foregroundStyle(Theme.quietInk)
                .fixedSize()
                .position(x: frame.midX, y: frame.minY + 28)
            notice(seat)
                .position(x: frame.midX, y: frame.minY + 47)
            if isOver, let score = soloScore(seat) {
                Text(score)
                    .font(.system(size: 11, weight: .semibold))
                    .fixedSize()
                    .position(x: frame.midX, y: frame.minY + 47)
            }
            ForEach(0..<total, id: \.self) { index in
                piece(seat, index, isVertical: false, short: short)
                    .offset(x: frame.midX - short, y: frame.minY + header + CGFloat(index) * step)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label(seat))
    }

    // MARK: Monte

    private var stock: some View {
        let count = state.stockCount
        let short = screen.small
        let isUsed = state.options.stock != .pass
        return Button(action: draw) {
            VStack(spacing: 5) {
                Text("Monte").font(.system(size: 11, weight: .semibold))
                ZStack {
                    ForEach(0..<min(3, count), id: \.self) { index in
                        DominoBackView(isVertical: false, short: short)
                            .offset(x: CGFloat(index) * 2, y: CGFloat(index) * -3)
                    }
                }
                .frame(width: 2 * short + 6, height: short + 6)
                Text(tileCount(count)).font(.system(size: 11)).monospacedDigit()
                if !isUsed {
                    Text("sem compra").font(.system(size: 10)).foregroundStyle(Theme.quietInk)
                }
            }
            .padding(6)
            .background {
                if canDraw {
                    RoundedRectangle(cornerRadius: 10).fill(Theme.cell).strokeBorder(Theme.selection, lineWidth: 2)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(canDraw)
        .accessibilityLabel("Monte, \(tileCount(count))")
        .accessibilityHint(canDraw ? "Comprar uma peça" : "")
        .placed(in: screen.right)
    }
}
