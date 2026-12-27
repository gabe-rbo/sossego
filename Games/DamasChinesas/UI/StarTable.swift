import DamasChinesasRules
import SuiteCore
import SuiteUI
import SwiftUI

/// A estrela e quem joga: ao lado quando a janela é larga, em uma faixa no alto quando não é.
struct StarTable: View {
    let state: StarState
    let session: GameSession<DamasChinesasRules>

    private static let panel: CGFloat = 220

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            if size.width - Self.panel - 20 >= size.height * 0.84 {
                let star = StarGeometry(fitting: CGSize(width: size.width - Self.panel - 20, height: size.height), point: 0)
                HStack(spacing: 20) {
                    StarBoardView(state: state, session: session).frame(width: star.size.width + 4)
                    VStack(spacing: 6) {
                        ForEach(order, id: \.self) { StarPlayerRow(state: state, seat: $0) }
                    }
                    .frame(width: Self.panel)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 10) {
                    HStack(spacing: 6) {
                        ForEach(order, id: \.self) { StarPlayerChip(state: state, seat: $0, isShort: state.players > 3) }
                    }
                    .frame(height: 34)
                    StarBoardView(state: state, session: session)
                }
            }
        }
    }

    /// Na ordem em que se joga, a partir de quem olha.
    private var order: [Int] { (0..<state.players).map { ($0 + state.viewer) % state.players } }
}

@MainActor enum StarText {
    static func color(_ seat: Int) -> String { StarStyle.looks[seat].name }

    static func isSolo(_ state: StarState) -> Bool { state.options.opponent.level != nil }

    /// O nome de quem ocupa o lugar, ou `nil` para usar só a cor.
    static func person(_ seat: Int, _ state: StarState) -> String? {
        guard isSolo(state) else { return nil }
        let place = (seat - state.viewer + state.players) % state.players
        return place == 0 ? "Você" : RoomNames.name(place)
    }

    static func name(_ seat: Int, _ state: StarState) -> String { person(seat, state) ?? color(seat).capitalized }

    static func arrived(_ seat: Int, _ state: StarState) -> String { "\(state.arrived(seat)) de \(state.options.pieces)" }

    static func label(_ seat: Int, _ state: StarState) -> String {
        var parts = [name(seat, state)]
        if person(seat, state) != nil { parts.append("com as \(color(seat))") }
        if state.options.hasTeams, let partner = state.team(of: seat).first(where: { $0 != seat }) {
            parts.append("em dupla com as \(color(partner))")
        }
        parts.append("\(arrived(seat, state)) chegaram")
        if state.ending == nil, state.turn == seat { parts.append("joga agora") }
        return parts.joined(separator: ", ")
    }
}

private struct StarPlayerRow: View {
    let state: StarState
    let seat: Int

    var body: some View {
        let isTurn = state.ending == nil && state.turn == seat
        HStack(spacing: 10) {
            StarBall(seat: seat).frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(StarText.name(seat, state)).font(.headline).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(StarText.arrived(seat, state)).font(.callout.monospacedDigit()).foregroundStyle(Theme.quietInk)
                }
                Capsule().fill(Theme.line).frame(height: 5).overlay(alignment: .leading) {
                    GeometryReader { bar in
                        Capsule().fill(StarStyle.looks[seat].color)
                            .overlay(Capsule().strokeBorder(StarStyle.looks[seat].dark.opacity(0.6), lineWidth: 0.75))
                            .frame(width: bar.size.width * CGFloat(state.arrived(seat)) / CGFloat(state.options.pieces))
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Theme.selection.opacity(isTurn ? 0.16 : 0), in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.selection.opacity(isTurn ? 0.9 : 0), lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StarText.label(seat, state))
    }
}

private struct StarPlayerChip: View {
    let state: StarState
    let seat: Int
    /// Com muita gente só cabe o número.
    let isShort: Bool

    var body: some View {
        let isTurn = state.ending == nil && state.turn == seat
        HStack(spacing: 6) {
            StarBall(seat: seat).frame(width: 22, height: 22)
            if !isShort { Text(StarText.name(seat, state)).fontWeight(.semibold).lineLimit(1) }
            Text(isShort ? "\(state.arrived(seat))" : StarText.arrived(seat, state)).monospacedDigit().foregroundStyle(Theme.quietInk).fixedSize()
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
        .background(Theme.selection.opacity(isTurn ? 0.16 : 0), in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.selection.opacity(isTurn ? 0.9 : 0), lineWidth: 2))
        .help(StarText.label(seat, state))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StarText.label(seat, state))
    }
}
