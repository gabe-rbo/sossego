import ConchavoRules
import SuiteCore
import SuiteUI
import SwiftUI

@MainActor var conchavoNames: [String] {
    RoomNames.atTable(["Você", "Caju", "Umbu", "Pequi", "Jatobá", "Seriguela"])
}

@MainActor func name(_ seat: Int) -> String { conchavoNames[seat] }
@MainActor func of(_ seat: Int) -> String { seat == 0 ? "de você" : "de \(name(seat))" }
func coins(_ count: Int) -> String { count == 1 ? "1 moeda" : "\(count) moedas" }

extension Role {
    var name: String {
        switch self {
        case .treasurer: "Tesoureiro"
        case .reporter: "Jornalista"
        case .lawyer: "Advogado"
        case .trickster: "Malandro"
        case .seer: "Cartomante"
        }
    }

    var withArticle: String { (self == .seer ? "a " : "o ") + name }

    var symbol: String {
        switch self {
        case .treasurer: "building.columns.fill"
        case .reporter: "newspaper.fill"
        case .lawyer: "briefcase.fill"
        case .trickster: "hat.widebrim.fill"
        case .seer: "moon.stars.fill"
        }
    }

    /// O que o papel faz, em poucas palavras.
    var power: String {
        switch self {
        case .treasurer: "Imposto: 2 da mesa e 1 de alguém"
        case .reporter: "Denúncia: paga 4 e derruba um aliado"
        case .lawyer: "Barra denúncias contra você"
        case .trickster: "Golpe: toma até 2. Barra vaquinhas"
        case .seer: "Ganha 1 e pode trocar. Barra golpes"
        }
    }
}

extension Action {
    var name: String {
        switch self {
        case .work: "Trabalhar"
        case .potluck: "Vaquinha"
        case .scandal: "Escândalo"
        case .tax: "Imposto"
        case .denounce: "Denúncia"
        case .swindle: "Golpe"
        case .fortune: "Consulta"
        }
    }

    var effect: String {
        switch self {
        case .work: "+1, garantido"
        case .potluck: "+2, podem barrar"
        case .scandal: "Paga 7, tira um aliado"
        case .tax: "+2 e toma 1"
        case .denounce: "Paga 4, tira um aliado"
        case .swindle: "Toma até 2"
        case .fortune: "+1, pode trocar carta"
        }
    }
}

@MainActor
extension ConchavoEvent {
    var text: String {
        switch self {
        case .acted(let seat, let action, let target):
            let who = ConchavoUI.name(seat), claim = action.claim.map { "diz ter \($0.withArticle)" } ?? ""
            return switch action {
            case .work: "\(who) trabalha."
            case .potluck: "\(who) faz uma vaquinha."
            case .scandal: "\(who) paga 7 e arma um escândalo contra \(target.map(whom) ?? "")."
            case .tax: "\(who) \(claim) e cobra imposto \(target.map(of) ?? "")."
            case .denounce: "\(who) \(claim), paga 4 e denuncia \(target.map(whom) ?? "")."
            case .swindle: "\(who) \(claim) e dá um golpe em \(target.map(whom) ?? "")."
            case .fortune: "\(who) \(claim) e faz uma consulta."
            }
        case .blocked(let seat, let role):
            return "\(ConchavoUI.name(seat)) diz ter \(role.withArticle) e barra."
        case .challenged(let challenger, let seat, let role, let had):
            return "\(ConchavoUI.name(challenger)) duvida \(of(seat)). "
                + (had ? "Era verdade: mostrou \(role.withArticle) e trocou de carta." : "Era mentira!")
        case .lost(let seat, let role): return "\(ConchavoUI.name(seat)) perde \(role.withArticle)."
        case .succeeded(let seat, let action, _, let gained):
            switch action {
            case .scandal: return "Ninguém segura o escândalo."
            case .denounce: return "A denúncia pega."
            default: return "\(ConchavoUI.name(seat)) " + (gained > 0 ? "recebe \(coins(gained))." : "não recebe nada.")
            }
        case .stopped(_, let action, let blocker, let reward):
            let what = action == .potluck ? "A vaquinha não sai" : action == .denounce ? "A denúncia não pega" : "O golpe não sai"
            return "\(what)." + (reward > 0 ? " \(ConchavoUI.name(blocker)) fica com \(coins(reward))." : "")
        case .readFortune(let seat, let swapped):
            return "\(ConchavoUI.name(seat)) " + (swapped ? "trocou um aliado." : "ficou com os mesmos aliados.")
        }
    }

    /// Começa uma rodada na história.
    var opensTurn: Bool { if case .acted = self { true } else { false } }

    var isImportant: Bool {
        switch self {
        case .challenged, .lost: true
        default: false
        }
    }
}

@MainActor private func whom(_ seat: Int) -> String { seat == 0 ? "você" : ConchavoUI.name(seat) }
