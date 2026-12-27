import MutiraoRules
import SuiteCore
import SuiteUI
import SwiftUI

extension Role {
    var name: String {
        switch self {
        case .nurse: "Enfermeira"
        case .researcher: "Cientista"
        case .teacher: "Professora"
        case .builder: "Construtor"
        case .inspector: "Sanitarista"
        case .driver: "Motorista"
        case .pilot: "Piloto"
        }
    }

    var symbol: String {
        switch self {
        case .nurse: "cross.case.fill"
        case .researcher: "flask.fill"
        case .teacher: "book.fill"
        case .builder: "hammer.fill"
        case .inspector: "shield.fill"
        case .driver: "bus.fill"
        case .pilot: "airplane"
        }
    }

    var power: String {
        switch self {
        case .nurse: "Trata todos os casos de uma doença de uma vez. Com a cura achada, limpa a cidade sem gastar ação e não deixa a doença voltar a ela."
        case .researcher: "Acha uma cura com uma carta a menos."
        case .teacher: "Passa qualquer carta de cidade a quem está no mesmo lugar, e não só a da cidade em que estão."
        case .builder: "Ergue postos sem gastar carta."
        case .inspector: "Não deixa aparecer casos na cidade em que está nem nas vizinhas."
        case .driver: "Anda até duas ligações com uma ação."
        case .pilot: "Voa a qualquer cidade gastando uma carta de cidade qualquer."
        }
    }
}

extension Disease {
    var name: String { ["febre verde", "tosse amarela", "mancha roxa", "gripe azul"][rawValue] }
    var shortName: String { ["Febre", "Tosse", "Mancha", "Gripe"][rawValue] }
}

extension Aid {
    var name: String { ["Carona", "Noite tranquila", "Verba", "Vacinação", "Plantão"][rawValue] }
    var symbol: String { ["car.fill", "moon.zzz.fill", "banknote.fill", "syringe.fill", "clock.badge.fill"][rawValue] }
    var power: String {
        [
            "Leva a sua peça a qualquer cidade.", "Pula o próximo contágio.", "Ergue um posto em qualquer cidade.",
            "Tira do jogo uma cidade que já adoeceu: ela não sai mais no contágio.", "Mais duas ações nesta vez.",
        ][rawValue]
    }
    /// Precisa de uma cidade para valer.
    var needsCity: Bool { self == .ride || self == .grant || self == .vaccine }
}

extension Card {
    var name: String { city?.name ?? aid?.name ?? "Epidemia" }
}

@MainActor
extension MutiraoRules.State {
    /// O lugar que a tela trata como "você": o seu, ou o de quem age, se você joga por todos.
    var hero: Int { options.partners == .person ? decider ?? turn : 0 }

    func name(_ seat: Int) -> String {
        if options.partners == .person { return roles[seat].name }
        return seat == 0 ? "Você" : RoomNames.name(seat) ?? roles[seat].name
    }

    func turnTitle(_ seat: Int) -> String {
        seat == 0 && options.partners == .computer ? "Sua vez" : "Vez de \(name(seat))"
    }

    func text(_ event: MutiraoEvent) -> String {
        func list(_ names: [String]) -> String { names.formatted(.list(type: .and).locale(.init(identifier: "pt_BR"))) }
        switch event {
        case .moved(let seat, let city, let way):
            return "\(name(seat)) \(way == .road ? "vai a" : way == .post ? "vai de posto a posto até" : "voa a") \(city.name)."
        case .built(let seat, let city): return "\(name(seat)) ergue um posto em \(city.name)."
        case .treated(let seat, let city, let disease, let count):
            return "\(name(seat)) trata \(quantity(count, "caso", "casos")) de \(disease.name) em \(city.name)."
        case .gave(let giver, let other, let card):
            return "\(name(giver)) passa \(card.name) a \(other == 0 && options.partners == .computer ? "você" : name(other))."
        case .cured(let seat, let disease): return "\(name(seat)) achou a cura da \(disease.name)!"
        case .erased(let disease): return "A \(disease.name) acabou de vez."
        case .aided(let seat, let aid, let city): return "\(name(seat)) usa \(aid.name)\(city.map { ": \($0.name)" } ?? "")."
        case .drew(let seat, let cards):
            return cards.isEmpty ? "O monte acabou." : "\(name(seat)) comprou \(list(cards.map(\.name)))."
        case .discarded(let seat, let card): return "\(name(seat)) descarta \(card.name)."
        case .epidemic(let city): return "Epidemia em \(city.name)! As cidades que já adoeceram voltam ao topo do contágio."
        case .infected(let cities): return "Novos casos: \(list(cities.map(\.name)))."
        case .spared: return "Noite tranquila: ninguém adoeceu."
        case .outbreak(let city, let disease): return "Surto de \(disease.name) em \(city.name)!"
        }
    }

    /// As cidades em que algo ruim acabou de acontecer.
    var fresh: Set<City> {
        var found: Set<City> = []
        for event in log.reversed() {
            switch event {
            case .infected(let cities): return found.union(cities)
            case .epidemic(let city), .outbreak(let city, _): found.insert(city)
            case .drew: if !found.isEmpty { return found }
            case .aided, .discarded, .spared, .erased: continue
            default: return found
            }
        }
        return found
    }
}
