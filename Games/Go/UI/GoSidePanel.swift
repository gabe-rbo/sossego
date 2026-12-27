import GoRules
import SuiteCore
import SuiteUI
import SwiftUI

/// Os botões da partida, iguais no painel e na barra.
@MainActor
struct GoActions {
    let state: GoState
    let session: GameSession<GoRules>
    let canMove: Bool
    @Binding var confirmsResign: Bool

    var pass: some View {
        Button { session.play(.pass) } label: { Text("Passar").frame(maxWidth: .infinity) }
            .buttonStyle(.glass)
            .disabled(!canMove)
            .help("Passar a vez (P)")
    }

    var resign: some View {
        Button { confirmsResign = true } label: { Text("Desistir").frame(maxWidth: .infinity) }
            .buttonStyle(.glass)
            .disabled(!canMove)
            .help("Desistir da partida (D)")
    }

    var accept: some View {
        Button { session.play(.accept) } label: { Text("Aceitar resultado").frame(maxWidth: .infinity) }
            .buttonStyle(.glassProminent)
            .disabled(!session.acceptsInput)
            .help("Aceitar o resultado (Return)")
    }

    var resume: some View {
        Button { session.play(.resume) } label: { Text("Continuar jogando").frame(maxWidth: .infinity) }
            .buttonStyle(.glass)
            .disabled(!session.acceptsInput)
            .help("Voltar a jogar (C)")
    }
}

/// Painel ao lado do tabuleiro, nas janelas largas.
struct GoSidePanel: View {
    let state: GoState
    let actions: GoActions

    var body: some View {
        // Quem está jogando contra o computador fica embaixo.
        let bottom = state.computerSeat == nil ? GoColor.black : state.humanColor
        let score = state.phase == .playing || state.resigned != nil ? nil : state.score
        VStack(alignment: .leading, spacing: 10) {
            player(bottom.opposite, score: score.map { bottom == .black ? $0.white : $0.black })
            player(bottom, score: score.map { bottom == .black ? $0.black : $0.white })
            VStack(alignment: .leading, spacing: 2) {
                Text("Komi \(GoText.number(state.komi)) para as brancas")
                if state.options.handicap > 0 { Text("Vantagem de \(state.options.handicap) pedras") }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            Divider()
            status
            Spacer(minLength: 0)
            switch state.phase {
            case .playing:
                actions.pass
                actions.resign
            case .counting:
                actions.accept
                actions.resume
            case .over:
                EmptyView()
            }
        }
        .controlSize(.large)
    }

    @ViewBuilder private var status: some View {
        switch state.phase {
        case .playing:
            Text(GoText.turn(state)).font(.title3.weight(.semibold))
            if let passed = state.passed {
                Label(GoText.passed(passed), systemImage: "hand.raised")
            }
        case .counting:
            Text("Contagem").font(.title3.weight(.semibold))
            Text("Clique em um grupo para trocar entre vivo e morto. Os quadrados mostram de quem é cada ponto.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        case .over:
            Text(GoText.outcome(state))
                .font(.title3.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Durante o jogo o número é o de capturas; na contagem, o de pontos.
    private func player(_ color: GoColor, score: Int?) -> some View {
        let isTurn = state.phase == .playing && state.turn == color
        let captures = state.captures[color.seat.index]
        let role: String? = state.options.opponent.level.map { color == state.humanColor ? "Você" : RoomNames.opponent ?? $0.name }
        let number = score.map(GoText.number) ?? "\(captures)"
        let unit = score.map { $0 < 4 ? "ponto" : "pontos" } ?? (captures == 1 ? "capturada" : "capturadas")
        return HStack(spacing: 10) {
            GoStoneView(color: color).frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(color.name).font(.headline)
                if let role { Text(role).font(.callout).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 0) {
                Text(number).font(.system(size: 26, weight: .semibold, design: .rounded)).monospacedDigit()
                Text(unit).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Theme.selection.opacity(isTurn ? 0.16 : 0), in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.selection.opacity(isTurn ? 0.9 : 0), lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            ([color.name, role, "\(number) \(unit)", isTurn ? "joga agora" : nil] as [String?])
                .compactMap(\.self).joined(separator: ", "))
    }
}

/// Barra embaixo do tabuleiro, nas janelas estreitas.
struct GoBar: View {
    let state: GoState
    let actions: GoActions

    var body: some View {
        HStack(spacing: 8) {
            if state.phase == .counting {
                let score = state.score
                text("Pretas \(GoText.number(score.black)) · Brancas \(GoText.number(score.white))",
                     "Clique num grupo: vivo ou morto")
                actions.resume.fixedSize()
                actions.accept.fixedSize()
            } else {
                GoStoneView(color: state.turn).frame(width: 24, height: 24).accessibilityHidden(true)
                text(state.passed.map { "\(GoText.passed($0)) · \(GoText.turn(state))" } ?? GoText.turn(state),
                     "Capturas \(state.captures[0]) × \(state.captures[1]) · Komi \(GoText.number(state.komi))")
                    .accessibilityLabel("""
                        \(GoText.turn(state)). \(state.passed.map(GoText.passed) ?? "") Pretas capturaram \
                        \(state.captures[0]), brancas capturaram \(state.captures[1]). Komi \(GoText.number(state.komi)).
                        """)
                actions.pass.frame(width: 90)
                actions.resign.frame(width: 90)
            }
        }
        .controlSize(.large)
    }

    private func text(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.headline)
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
