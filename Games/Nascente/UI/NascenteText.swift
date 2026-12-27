import NascenteRules
import SuiteUI

/// Os textos do jogo. Quem olha é sempre o lugar 0.
enum NascenteText {
    static let branches = ["Campo", "Caminhos", "Serra", "Águas e matas"]

    /// O povo se chama pelo ramo em que começou, que todos conhecem.
    static func people(_ origin: Int) -> String { ["Roceiros", "Tropeiros", "Serranos", "Ribeirinhos"][origin] }
    static func name(_ seat: Int, _ state: NascenteState) -> String { seat == 0 ? "Você" : seat < 0 ? "Ninguém" : people(state.origin[seat]) }
    /// "dos Tropeiros", "sua".
    static func of(_ seat: Int, _ state: NascenteState) -> String { seat == 0 ? "sua" : seat < 0 ? "sem povo" : "dos \(name(seat, state))" }

    static func food(_ count: Int) -> String { quantity(count, "víver", "víveres") }

    static func terrain(_ terrain: Terrain) -> String {
        switch terrain {
        case .unknown: "Não descoberta"
        case .field: "Campo"
        case .wood: "Mata"
        case .hill: "Serra"
        case .water: "Água"
        }
    }

    static func goods(_ goods: Goods) -> String? {
        switch goods {
        case .none: nil
        case .fruit: "frutas"
        case .game: "caça"
        case .fish: "peixes"
        case .soil: "terra preta"
        case .ore: "veio de minério"
        case .spring: "nascente"
        }
    }

    static func work(_ work: Work, _ goods: Goods = .none) -> String {
        switch work {
        case .gather: goods == .game ? "Caçar" : goods == .fish ? "Pescar" : "Colher"
        case .farm: "Roça"
        case .mine: "Mina"
        case .market: "Feira"
        case .road: "Estrada"
        case .wall: "Muralha"
        case .feast: "Festa"
        }
    }

    static func effect(_ work: Work) -> String {
        switch work {
        case .gather, .feast: "Traz 1 morador"
        case .farm, .mine: "Traz 2 moradores"
        case .market: "Rende 1 víver por vez para cada roça ou mina vizinha, até 3"
        case .road: "Tropas andam o dobro, e cada vila ligada à capital rende mais"
        case .wall: "Quem defende a vila resiste muito mais"
        }
    }

    static func unit(_ kind: UnitKind) -> String {
        switch kind {
        case .scout: "Batedor"
        case .spear: "Lanceiro"
        case .archer: "Arqueiro"
        case .rider: "Cavaleiro"
        case .engine: "Trabuco"
        case .guardian: "Guarda"
        }
    }

    static func describe(_ kind: UnitKind) -> String {
        let stats = kind.stats
        let note = switch kind {
        case .scout: "Anda longe e enxerga a duas casas."
        case .spear: "Serve para tudo."
        case .archer: "Atira a duas casas."
        case .rider: "Chega depressa."
        case .engine: "Atira a três casas, mas não na vez em que anda."
        case .guardian: "Lento e difícil de derrubar."
        }
        return "\(note) Ataque \(stats.attack), defesa \(stats.defense), custa \(food(stats.cost))."
    }

    static func skill(_ skill: Skill) -> String {
        switch skill {
        case .farming: "Lavoura"
        case .feasts: "Festejos"
        case .trade: "Comércio"
        case .riding: "Montaria"
        case .roads: "Estradas"
        case .couriers: "Correio"
        case .climbing: "Escalada"
        case .mining: "Mineração"
        case .forge: "Forja"
        case .fishing: "Pesca"
        case .archery: "Arco"
        case .engines: "Engenho"
        }
    }

    static func effect(_ skill: Skill) -> String {
        switch skill {
        case .farming: "Roças em terra preta"
        case .feasts: "Uma festa por vez em cada vila"
        case .trade: "Feiras junto de roças e minas"
        case .riding: "Cavaleiros"
        case .roads: "Estradas, e +1 víver por vila ligada"
        case .couriers: "Mais +1 víver por vila ligada"
        case .climbing: "Subir a serra, e ver longe de lá"
        case .mining: "Minas nos veios"
        case .forge: "Guardas e muralhas"
        case .fishing: "Pescar nas águas do território"
        case .archery: "Arqueiros"
        case .engines: "Trabucos"
        }
    }

    static func reward(_ reward: Reward) -> (title: String, note: String) {
        switch reward {
        case .granary: ("Celeiro", "+1 víver por vez")
        case .bounty: ("Fartura", "\(Reward.bountyFood) víveres agora")
        case .borders: ("Divisas", "território até 2 casas")
        case .school: ("Escola", "\(Reward.schoolLessons) saberes pela metade")
        case .palisade: ("Paliçada", "muralha já pronta")
        case .square: ("Praça", "+2 víveres por vez")
        case .monument: ("Monumento", "+40 de prestígio, +1 víver")
        case .barracks: ("Quartel", "um guarda de graça")
        }
    }

    static func line(_ event: Event, _ state: NascenteState) -> String {
        func who(_ seat: Int) -> String { name(seat, state) }
        func verb(_ seat: Int, _ mine: String, _ theirs: String) -> String { seat == 0 ? "Você \(mine)" : "Os \(who(seat)) \(theirs)" }
        switch event {
        case .founded(let seat, _): return verb(seat, "fundou uma vila.", "fundaram uma vila.")
        case .took(let seat, let old, _):
            let whose = old < 0 ? "uma vila sem povo" : old == 0 ? "uma vila sua" : "uma vila dos \(who(old))"
            return verb(seat, "tomou \(whose).", "tomaram \(whose).")
        case .grew(let seat, _, let level): return seat == 0 ? "Uma vila sua chegou ao nível \(level)." : "Uma vila dos \(who(seat)) chegou ao nível \(level)."
        case .learned(_, let skill): return "Você aprendeu \(self.skill(skill))."
        case .fell(let seat, let by): return seat == 0 ? "Você perdeu a capital para os \(who(by))." : "Os \(who(seat)) perderam a capital para \(by == 0 ? "você" : "os \(who(by))") e saíram da partida."
        case .resisted(let seat, _, let damage, let kills):
            let what = seat == 0 ? "Os moradores de uma vila sua" : "Os moradores de uma vila dos \(who(seat))"
            return "\(what) feriram quem a cercava: \(damage) de dano\(kills ? ", e a tropa caiu" : "")."
        case .struck(let strike):
            func piece(_ kind: UnitKind, _ seat: Int) -> String { "\(unit(kind)) \(seat == 0 ? "seu" : "dos \(who(seat))")" }
            var text = "\(piece(strike.attackerKind, strike.attacker)) atacou \(piece(strike.defenderKind, strike.defender)): \(strike.damage) de dano"
            if strike.killsDefender { text += ", e ele caiu" } else if strike.answer > 0 { text += ", levou \(strike.answer)" }
            return text + (strike.killsAttacker ? " e caiu." : ".")
        }
    }
}
