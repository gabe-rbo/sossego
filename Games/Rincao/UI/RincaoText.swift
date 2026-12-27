import RincaoRules
import SuiteCore
import SuiteUI

/// Nomes e frases.
@MainActor
enum RincaoText {
    static var names: [String] { RoomNames.atTable(["Você", "Zefa", "Bento", "Ritinha"]) }

    static func name(_ seat: Int) -> String { names[seat] }

    static func list(_ goods: Goods) -> String {
        Good.allCases.filter { goods[$0] > 0 }.map { goods[$0] == 1 ? "1 \($0.name)" : "\(goods[$0]) \($0.name)s" }.formatted(.list(type: .and).locale(.init(identifier: "pt_BR")))
    }

    static func points(_ count: Int) -> String { count == 1 ? "1 ponto" : "\(count) pontos" }

    /// Uma linha do que aconteceu, ou `nil` quando não vale contar.
    static func line(_ event: Happening, theft: RincaoState.Theft?) -> String? {
        func who(_ seat: Int) -> String { name(seat) }
        func you(_ seat: Int, _ yours: String, _ others: String) -> String { seat == 0 ? "Você \(yours)" : "\(who(seat)) \(others)" }
        switch event {
        case .rolled(let seat, let a, let b): return you(seat, "tirou \(a + b).", "tirou \(a + b).")
        case .gained(let seat, let goods): return you(seat, "recebeu \(list(goods)).", "recebeu \(list(goods)).")
        case .shortage(let good): return "Acabou no armazém: \(good.name)."
        case .built(let seat, let building):
            return switch building {
            case .road: you(seat, "abriu uma estrada.", "abriu uma estrada.")
            case .ranch: you(seat, "ergueu um rancho.", "ergueu um rancho.")
            case .town: you(seat, "fez uma vila.", "fez uma vila.")
            }
        case .boughtCard(let seat): return you(seat, "comprou uma carta.", "comprou uma carta.")
        case .played(let seat, let card): return you(seat, "jogou \(card.name).", "jogou \(card.name).")
        case .tookAll(let seat, let good, let count):
            return you(seat, "levou de todos: \(count) de \(good.name).", "levou de todos: \(count) de \(good.name).")
        case .tookFromStore(let seat, let goods): return you(seat, "pegou \(list(goods)).", "pegou \(list(goods)).")
        case .lost(let seat, let goods): return you(seat, "perdeu \(list(goods)).", "perdeu \(list(goods)).")
        case .moved(let seat, _): return you(seat, "mandou o Saci para outro terreno.", "mandou o Saci para outro terreno.")
        case .stole(let thief, let victim):
            var what = "um bem"
            if let theft, theft.by == thief, theft.from == victim { what = "1 \(theft.good.name)" }
            return "\(who(thief)) tirou \(what) de \(victim == 0 ? "você" : who(victim))."
        case .exchanged(let seat, let offer):
            return you(seat, "trocou \(list(offer.give)) por \(list(offer.take)) no armazém.", "trocou \(list(offer.give)) por \(list(offer.take)) no armazém.")
        case .offered(let seat, let offer): return "\(who(seat)): dou \(list(offer.give)) por \(list(offer.take))."
        case .replied(let seat, let reply):
            return switch reply {
            case .yes: you(seat, "topou.", "topou.")
            case .no: you(seat, "recusou.", "recusou.")
            case .counter(let terms): "\(who(seat)): só dou \(list(terms.take)) por \(list(terms.give))."
            }
        case .traded(let seat, let other, let offer):
            return "\(who(seat)) deu \(list(offer.give)) a \(other == 0 ? "você" : who(other)) por \(list(offer.take))."
        case .longRoad(let seat):
            return seat.map { you($0, "tem a maior estrada: 2 pontos.", "tem a maior estrada: 2 pontos.") } ?? "Ninguém tem a maior estrada."
        case .manySieves(let seat): return you(seat, "tem mais peneiras: 2 pontos.", "tem mais peneiras: 2 pontos.")
        case .won(let seat): return you(seat, "venceu!", "venceu!")
        }
    }
}
