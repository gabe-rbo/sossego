import SuiteCore
import SwiftUI

/// Quanto se perde ao largar a partida em andamento.
enum Stake: Comparable {
    /// Nada que faça falta: a partida mal começou ou já acabou.
    case none
    /// Vale perguntar antes de Recomeçar, que é um atalho só e se aperta sem querer.
    case some
    /// Vale perguntar também depois de escolher as opções de outra partida.
    case high
}

extension GameSession {
    var stake: Stake {
        guard let match, !status.isFinished else { return .none }
        let moves = match.entries[..<match.cursor].count { $0.author == .human }
        return moves >= 300 ? .high : moves >= 15 ? .some : .none
    }
}

extension RealtimeSession {
    /// Lê a posição: não chame em um `body`, só na hora de agir.
    var stake: Stake {
        guard let run, !status.isFinished else { return .none }
        return run.played >= .seconds(600) ? .high : run.played >= .seconds(120) ? .some : .none
    }
}

/// Uma ação que apaga a partida em andamento, à espera de confirmação.
struct Discard {
    let title: String
    let action: String
    let run: () -> Void
}

extension View {
    /// Pergunta antes de apagar uma partida que custou a fazer.
    func confirming(_ discard: Binding<Discard?>) -> some View {
        confirmationDialog(
            discard.wrappedValue?.title ?? "",
            isPresented: Binding { discard.wrappedValue != nil } set: { if !$0 { discard.wrappedValue = nil } },
            presenting: discard.wrappedValue
        ) { waiting in
            Button(waiting.action, role: .destructive, action: waiting.run)
            Button("Continuar esta", role: .cancel) {}
        } message: { _ in
            Text("O que você fez nesta partida será apagado, e não dá para desfazer.")
        }
    }
}
