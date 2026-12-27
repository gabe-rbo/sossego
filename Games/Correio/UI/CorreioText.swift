import CorreioRules
import SuiteCore
import SuiteUI
import SwiftUI

@MainActor func name(_ seat: Int) -> String { RoomNames.atTable(["Você", "Caju", "Umbu", "Pequi"])[seat] }
@MainActor private func whom(_ seat: Int) -> String { seat == 0 ? "você" : name(seat) }

extension Guest {
    var name: String {
        switch self {
        case .gossip: "Fofoqueira"
        case .neighbor: "Vizinho"
        case .bully: "Valentão"
        case .godmother: "Madrinha"
        case .dancer: "Pé de Valsa"
        case .courier: "Carteiro"
        case .bride: "Noiva"
        case .crush: "Amor Secreto"
        }
    }

    var withArticle: String {
        switch self {
        case .gossip, .godmother, .bride: "a \(name)"
        default: "o \(name)"
        }
    }

    var symbol: String {
        switch self {
        case .gossip: "bubble.left.and.bubble.right.fill"
        case .neighbor: "eye.fill"
        case .bully: "figure.boxing"
        case .godmother: "umbrella.fill"
        case .dancer: "figure.socialdance"
        case .courier: "envelope.fill"
        case .bride: "camera.macro"
        case .crush: "heart.fill"
        }
    }

    var power: String {
        switch self {
        case .gossip: "Chute a carta de alguém. Se acertar, a pessoa sai."
        case .neighbor: "Espie a carta de alguém."
        case .bully: "Compare com alguém. Sai quem tiver a menor."
        case .godmother: "Ninguém mexe com você até a sua próxima vez."
        case .dancer: "Alguém, ou você, larga a carta e compra outra."
        case .courier: "Troque de carta com alguém."
        case .bride: "Se estiver com 5 ou 6, tem de sair a Noiva."
        case .crush: "Se sair da sua mão, você está fora."
        }
    }

    /// Para a lista ao lado.
    var summary: String {
        switch self {
        case .gossip: "chuta uma carta"
        case .neighbor: "espia uma carta"
        case .bully: "a menor sai"
        case .godmother: "protege"
        case .dancer: "larga e compra outra"
        case .courier: "troca de carta"
        case .bride: "sai se vier 5 ou 6"
        case .crush: "não pode largar"
        }
    }
}

@MainActor
extension CorreioEvent {
    var text: String {
        switch self {
        case .played(let seat, let guest, let target, let guess):
            let start = "\(CorreioUI.name(seat)) joga \(guest.withArticle)"
            guard let target else {
                return switch guest {
                case .godmother: "\(start) e ganha proteção."
                case .bride: "\(start)."
                case .crush: "\(CorreioUI.name(seat)) larga o Amor Secreto."
                default: "\(start), mas todos estão protegidos."
                }
            }
            return switch guest {
            case .gossip: "\(start): \(target == 0 ? "você tem" : "\(CorreioUI.name(target)) tem") \(guess?.withArticle ?? "")?"
            case .neighbor: target == 0 ? "\(start) e espia a sua carta." : "\(start) e espia a carta de \(CorreioUI.name(target))."
            case .bully: "\(start) contra \(whom(target))."
            case .dancer: target == seat ? "\(start) para trocar a própria carta." : "\(start) e tira \(whom(target)) para dançar."
            default: "\(start) e troca de carta com \(whom(target))."
            }
        case .guessed(let right): return right ? "Acertou!" : "Errou."
        case .compared(let loser): return loser == nil ? "Empate, ninguém sai." : "\(CorreioUI.name(loser!)) tem a menor."
        case .discarded(let seat, let guest): return "\(CorreioUI.name(seat)) larga \(guest.withArticle) e compra outra."
        case .out(let seat, let guest): return "\(CorreioUI.name(seat)) sai da rodada com \(guest.withArticle)."
        }
    }

    var opensTurn: Bool { if case .played = self { true } else { false } }
    var isImportant: Bool { if case .out = self { true } else { false } }
}
