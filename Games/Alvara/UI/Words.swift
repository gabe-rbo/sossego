import AlvaraRules
import Foundation
import SuiteUI

/// Nomes e frases que a tela usa.
enum Words {
    static let stages = ["Povoado", "Vila", "Cidade", "Polo regional", "Metrópole"]

    static func money(_ value: Int) -> String {
        (value < 0 ? "−" : "") + "R$ " + number(abs(value))
    }

    static func number(_ value: Int) -> String { value.formatted(.number.locale(Locale(identifier: "pt_BR"))) }

    static func block(_ block: Block) -> String {
        switch block {
        case .empty: "Terreno livre"
        case .street: "Rua"
        case .avenue: "Avenida"
        case .homes: "Moradia"
        case .shops: "Comércio"
        case .works: "Oficinas"
        case .tower: "Caixa-d'água"
        case .coal: "Usina"
        case .solar: "Usina solar"
        case .park: "Praça"
        case .school: "Escola"
        case .clinic: "Posto de saúde"
        }
    }

    /// Curto, para a barra.
    static func short(_ block: Block) -> String {
        switch block {
        case .tower: "Água"
        case .solar: "Solar"
        case .clinic: "Posto"
        default: self.block(block)
        }
    }

    static func note(_ block: Block) -> String {
        switch block {
        case .empty: ""
        case .street: "Arraste para traçar. A rua leva gente, luz e água, e atende lotes a até duas casas. Sobre a água, vira ponte."
        case .avenue: "Aguenta mais que o triplo do trânsito de uma rua. Oficinas precisam dela por perto para crescer. Pode ir por cima de uma rua."
        case .homes: "Arraste para marcar os lotes. Os moradores constroem se houver luz, água e trabalho."
        case .shops: "Vive de quem mora por perto. Dá emprego."
        case .works: "Dá muito emprego e solta fumaça. Deixe longe das casas."
        case .tower: "Leva água pelas ruas para \(block.supply) unidades."
        case .coal: "Leva luz pelas ruas para \(block.supply) unidades. Suja o ar em volta."
        case .solar: "Leva luz pelas ruas para \(block.supply) unidades, sem fumaça."
        case .park: "Valoriza os terrenos em volta."
        case .school: "Moradias precisam dela por perto para crescer. Também valoriza a vizinhança."
        case .clinic: "Os prédios mais altos só aparecem perto de um posto."
        }
    }

    static func reason(_ reason: Reason) -> String {
        switch reason {
        case .noRoad: "falta uma rua a até duas casas"
        case .noPower: "falta luz"
        case .noWater: "falta água"
        case .lowValue(let needs): "o terreno precisa valer \(needs): faltam praças, escola ou vista"
        case .polluted: "a fumaça espanta"
        case .jammed: "o trânsito espanta"
        case .noSchool: "falta escola por perto"
        case .noClinic: "falta posto de saúde por perto"
        case .fewCustomers(let needs): "faltam fregueses: \(number(needs)) moradores por perto"
        case .noAvenue: "falta uma avenida ao lado"
        case .noDemand: "ninguém procura agora"
        }
    }

    static func symbol(_ reason: Reason) -> String {
        switch reason {
        case .noRoad: "road.lanes"
        case .noPower: "bolt.fill"
        case .noWater: "drop.fill"
        case .lowValue, .fewCustomers, .noDemand: "arrow.down"
        case .polluted: "smoke.fill"
        case .jammed: "car.fill"
        case .noSchool: "book.closed.fill"
        case .noClinic: "cross.fill"
        case .noAvenue: "road.lanes"
        }
    }

    static func problem(_ problem: AlvaraRules.Problem, price: Int) -> String {
        switch problem {
        case .locked: "Esta obra ainda não foi liberada"
        case .water: "Sobre a água só passam pontes"
        case .occupied: "Já há algo aqui. Demola antes"
        case .noMoney: "Custa \(Words.money(price)), e não há dinheiro para isso"
        case .nothing: "Nada muda aqui"
        }
    }

    static func request(_ request: Request) -> String {
        switch request.kind {
        case .parks: "Queremos \(quantity(request.goal, "praça", "praças"))"
        case .school: "Escola perto de \(request.goal)% dos moradores"
        case .clinic: "Posto de saúde perto de \(request.goal)% dos moradores"
        case .cleanAir: "\(request.goal)% dos moradores longe da fumaça"
        case .savings: "Guarde \(money(request.goal)) em caixa"
        case .tallHomes: "\(quantity(request.goal, "prédio alto", "prédios altos")) de moradia"
        case .bigShops: "\(quantity(request.goal, "comércio", "comércios")) no nível 3"
        case .bigWorks: "\(quantity(request.goal, "oficina", "oficinas")) no nível 3"
        case .comfort: "Bairros valendo \(request.goal) em média"
        }
    }

    static func progress(_ request: Request, _ now: Int) -> String {
        switch request.kind {
        case .school, .clinic, .cleanAir: "\(now)%"
        case .savings: money(now)
        default: "\(now) de \(request.goal)"
        }
    }
}

extension Terrain {
    var name: String {
        switch self {
        case .valley: "Várzea"
        case .hills: "Serra"
        case .coast: "Litoral"
        case .island: "Ilha"
        }
    }
}

extension Challenge {
    var name: String { ["Folgado", "Normal", "Apertado", "Severo"][rawValue] }
}
