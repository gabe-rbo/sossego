import CanteiroRules
import SuiteCore
import SuiteUI
import SwiftUI

@MainActor
extension CanteiroState {
    /// Em uma sala, a pessoa deste lugar.
    func roomName(ofSeat seat: Int) -> String? {
        let count = options.table.seatCount
        return RoomNames.name((seat - personSeat + count) % count)
    }
}

/// Os jardineiros, um aviso curto e os botões de girar e virar.
struct CanteiroSidePanel: View {
    let facts: CanteiroFacts
    let message: String
    let isWarning: Bool
    let canTurn: Bool
    let turn: () -> Void
    let flip: () -> Void

    private var state: CanteiroState { facts.state }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 4) {
                ForEach(0..<state.colorCount, id: \.self, content: gardener)
            }
            // Os jardineiros nunca encolhem para dar lugar ao aviso.
            .fixedSize(horizontal: false, vertical: true)
            Text(message)
                .font(.callout)
                .fontWeight(isWarning ? .semibold : .regular)
                .foregroundStyle(isWarning ? AnyShapeStyle(Theme.error) : AnyShapeStyle(.secondary))
                .lineLimit(4)
                .minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: false)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            HStack(spacing: 8) {
                Button(action: turn) { Label("Girar", systemImage: "rotate.right").frame(maxWidth: .infinity) }
                    .help("Girar (R ou roda do mouse)")
                Button(action: flip) {
                    Label("Virar", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                        .frame(maxWidth: .infinity)
                }
                .help("Virar no espelho (F)")
            }
            .labelStyle(CanteiroButtonLabel())
            .buttonStyle(.glass)
            .disabled(!canTurn)
        }
    }

    /// Quem joga com esta cor.
    private func owner(_ color: Int) -> String {
        let table = state.options.table
        let seat = table.seat(of: color)
        guard let level = state.options.opponent.level else {
            return table == .pairs ? "Dupla \(table.team(of: seat) + 1)"
                : table == .twoColors ? "Pessoa \(seat + 1)" : "Pessoa"
        }
        if seat == state.personSeat { return "Você" }
        return state.roomName(ofSeat: seat) ?? level.name
    }

    /// O que vai ao lado do nome: quem parou e, nas duplas, quem joga com você.
    private func tag(_ color: Int) -> String? {
        if !state.isOver, state.stuck.contains(color), !state.hand(of: color).isEmpty { return "parou" }
        let table = state.options.table, seat = table.seat(of: color)
        let isPartner = state.options.opponent.level != nil && table == .pairs && seat != state.personSeat
            && table.team(of: seat) == table.team(of: state.personSeat)
        return isPartner ? "parceiro" : nil
    }

    private func status(_ color: Int) -> String {
        let hand = state.hand(of: color)
        if state.isOver {
            let score = state.score(ofColor: color)
            return (score > 0 ? "+" : score < 0 ? "−" : "") + quantity(abs(score), "ponto", "pontos")
        }
        if hand.isEmpty { return "plantou tudo" }
        return "faltam \(hand.reduce(0) { $0 + $1.size })"
    }

    private func gardener(_ color: Int) -> some View {
        let isTurn = !state.isOver && state.turn == color
        return HStack(spacing: 8) {
            CanteiroSwatch(color: color)
                .opacity(state.stuck.contains(color) && !state.isOver ? 0.45 : 1)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3) {
                    Text(CanteiroFlower.all[color].name).fontWeight(.semibold)
                    if isTurn { Image(systemName: "arrowtriangle.left.fill").font(.system(size: 8)) }
                    if let tag = tag(color) { Text(tag).font(.caption).foregroundStyle(.secondary) }
                }
                HStack(spacing: 0) {
                    Text(owner(color))
                    Text(" · \(status(color))").layoutPriority(1)
                }
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .font(.callout)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(isTurn ? Theme.cell : .clear, in: .rect(cornerRadius: 8))
        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(isTurn ? Theme.selection : .clear, lineWidth: 2) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(CanteiroFlower.all[color].name), \(owner(color)), \(status(color))" + (tag(color).map { ", \($0)" } ?? "") + (isTurn ? ", é a vez" : ""))
    }
}

/// Ícone e texto lado a lado; só o ícone quando a coluna é estreita.
private struct CanteiroButtonLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) {
                configuration.icon
                configuration.title.fixedSize()
            }
            configuration.title.fixedSize()
        }
    }
}
