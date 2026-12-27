/// A figura de uma carta. Uma troca pede três iguais ou três diferentes.
public enum Figure: Int, CaseIterable, Sendable { case sun, moon, star }

/// As cartas são números: uma para cada terra e dois curingas depois delas.
public enum ContendaCards {
    public static let wildCount = 2

    /// `nil` no curinga.
    public static func figure(_ card: Int, in world: World) -> Figure? {
        card < world.count ? Figure(rawValue: card % 3) : nil
    }

    public static func isSet(_ cards: [Int], in world: World) -> Bool {
        guard cards.count == 3, Set(cards).count == 3 else { return false }
        let figures = Set(cards.compactMap { figure($0, in: world) }), wild = cards.count { $0 >= world.count }
        // Todas iguais ou todas diferentes, com o curinga no lugar do que faltar.
        return figures.count <= 1 || figures.count + wild == 3
    }

    /// Todas as trocas possíveis com uma mão.
    public static func sets(in hand: [Int], world: World) -> [[Int]] {
        let hand = hand.sorted()
        var found: [[Int]] = []
        for a in hand.indices {
            for b in hand.indices where b > a {
                for c in hand.indices where c > b && isSet([hand[a], hand[b], hand[c]], in: world) { found.append([hand[a], hand[b], hand[c]]) }
            }
        }
        return found
    }

    /// Tropas da troca de número `index`, a partir de zero.
    public static func growingValue(_ index: Int) -> Int {
        let steps = [4, 6, 8, 10, 12, 15]
        return index < steps.count ? steps[index] : 15 + 5 * (index - steps.count + 1)
    }

    public static func value(_ cards: [Int], options: ContendaOptions, exchanges: Int) -> Int {
        switch options.exchange {
        case .none: return 0
        case .growing: return growingValue(exchanges)
        case .fixed:
            let world = options.world
            let figures = Set(cards.compactMap { figure($0, in: world) }), wild = cards.count { $0 >= world.count }
            // Com curinga vale a leitura melhor: três diferentes.
            if figures.count + wild >= 3 { return 10 }
            return switch figures.first {
            case .sun: 4
            case .moon: 6
            case .star, nil: 8
            }
        }
    }
}

/// O que um lugar precisa fazer para vencer.
public enum Goal: Codable, Hashable, Sendable {
    /// Ficar com a mesa toda.
    case last
    case lands(Int)
    /// Tantas terras com pelo menos duas tropas em cada.
    case garrisons(Int)
    /// Estas regiões inteiras e, se `plusOne`, mais uma qualquer.
    case regions([Int], plusOne: Bool)
    /// Eliminar um lugar. Se outro o eliminar antes, vira `lands`.
    case eliminate(Int)
    /// O objetivo de outra pessoa, que não se vê.
    case hidden

    func isMet(by seat: Int, in table: ContendaTable) -> Bool {
        switch self {
        case .last, .hidden: return false
        case .lands(let count): return table.lands(seat) >= count
        case .garrisons(let count): return table.owner.indices.count { table.owner[$0] == seat && table.troops[$0] >= 2 } >= count
        case .regions(let wanted, let plusOne):
            let held = table.world.regions.indices.filter { table.holds(seat, region: $0) }
            return wanted.allSatisfy(held.contains) && held.count >= wanted.count + (plusOne ? 1 : 0)
        case .eliminate(let target): return !table.isAlive[target]
        }
    }
}

extension ContendaOptions {
    /// Terras do objetivo de conquistar terras, que também substitui o de eliminar quem outro já eliminou.
    public var landGoal: Int { map == .innerSea ? 23 : 14 }

    /// Os objetivos secretos que podem sair, com o de eliminar cada lugar no fim.
    public var goals: [Goal] {
        guard aim == .secret else { return [] }
        var goals: [Goal]
        switch map {
        case .innerSea:
            // Serrania, Mata Funda, Ermo, Ilhas do Sal, Baixio, Pontal.
            goals = [.lands(landGoal), .garrisons(17), .regions([1, 3], plusOne: false), .regions([1, 5], plusOne: false),
                     .regions([0, 4], plusOne: false), .regions([2, 4], plusOne: false), .regions([0, 5], plusOne: true), .regions([2, 3], plusOne: true)]
        case .twoShores:
            // Planalto, Sertãozinho, Litoral, Alto da Serra.
            goals = [.lands(landGoal), .garrisons(11), .regions([0, 1], plusOne: false), .regions([0, 2], plusOne: false), .regions([0, 3], plusOne: false),
                     .regions([1, 2], plusOne: false), .regions([1, 3], plusOne: false), .regions([2, 3], plusOne: false)]
        }
        // A dois, eliminar o outro já é ser o último.
        if players > 2 { goals += (0..<players).map { .eliminate($0) } }
        return goals
    }
}
