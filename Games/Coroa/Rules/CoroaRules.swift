import SuiteCore

/// Um RPG clássico: andar por um reino, lutar por turnos, subir de nível e juntar os pedaços de uma coroa.
public enum CoroaRules: GameRules {
    public enum Move: Codable, Equatable, Sendable {
        /// Anda uma casa ou, se ela está ocupada, só se vira.
        case walk(GridDirection)
        /// Fala, abre, puxa ou entra no que está à frente.
        case interact
        /// Fecha a conversa.
        case proceed
        /// Sai da loja ou da pousada.
        case leave
        case rest
        case buy(Item, Int)
        case sell(Item, Int)
        /// Troca o que o herói usa; `nil` guarda na bolsa.
        case equip(HeroKind, GearSlot, Item?)
        case use(Item, HeroKind?)
        case cast(Skill, by: HeroKind, on: HeroKind?)
        /// Volta a uma vila conhecida, com a técnica de Lia ou uma pena.
        case travel(Place)
        case fight(Command)
        /// Fecha uma batalha terminada.
        case collect
    }

    public static let rulesVersion = 1
    public static let defaultOptions = CoroaOptions()

    public static func newGame(options: CoroaOptions, seed: UInt64) throws -> CoroaState {
        if var state = options.journey?.state {
            state.difficulty = options.difficulty
            state.encounters = options.encounters
            return state
        }
        let start = Spot(place: .village, point: GridPoint(12, 8))
        var state = CoroaState(
            difficulty: options.difficulty, encounters: options.encounters,
            party: [Hero(.tome, level: 1), Hero(.lia, level: 1)], bag: [], gold: 60, spot: start, haven: start,
            calm: 0, random: SeededGenerator(seed: seed))
        state.add(.herb, 3)
        state.scene = .message(Message(speaker: nil, pages: Story.opening))
        drawCalm(&state)
        return state
    }

    public static func status(of state: CoroaState) -> GameStatus {
        state.scene == .ended ? .finished(.solved) : .playing
    }

    /// Sorteios e o que estava dentro dos baús não se desfazem. Passos, compras e trocas, sim.
    public static func reveals(_ move: Move, from old: CoroaState, to new: CoroaState) -> Bool {
        old.random != new.random || old.marks.count != new.marks.count
    }

    public static func applying(_ move: Move, to state: CoroaState) -> CoroaState? {
        var next = state
        switch state.scene {
        case .field:
            guard inField(move, &next) else { return nil }
        case .message(let message):
            guard move == .proceed else { return nil }
            proceed(message, &next)
        case .shop(let shop):
            guard inShop(move, shop, &next) else { return nil }
        case .inn(let inn):
            switch move {
            case .leave: next.scene = .field
            case .rest:
                guard state.gold >= inn.price else { return nil }
                next.gold -= inn.price
                settle(&next)
                next.scene = .message(Message(speaker: inn.keeper, pages: ["Bom dia! Vocês dormiram bem e estão prontos para a estrada."]))
            default: return nil
            }
        case .battle(let battle):
            switch move {
            case .fight(let command):
                var arena = Arena(state, battle)
                guard arena.command(command) else { return nil }
                next = arena.result
            case .collect:
                guard let outcome = battle.outcome else { return nil }
                collect(outcome, battle, &next)
            default: return nil
            }
        case .ended: return nil
        }
        return next
    }

    // MARK: Campo

    private static func inField(_ move: Move, _ state: inout CoroaState) -> Bool {
        switch move {
        case .walk(let direction): return walk(direction, &state)
        case .interact: return interact(&state)
        case .equip(let kind, let slot, let item): return equip(kind, slot, item, &state)
        case .use(let item, let target): return use(item, on: target, &state)
        case .cast(let skill, let caster, let target): return cast(skill, by: caster, on: target, &state)
        case .travel(let place):
            guard state.canTravel, state.towns.contains(place), place != state.spot.place else { return false }
            if let lia = state.party.firstIndex(where: { $0.skills.contains(.homeward) && $0.energy >= Skill.homeward.spec.cost }) {
                state.party[lia].energy -= Skill.homeward.spec.cost
            } else {
                state.add(.feather, -1)
            }
            enter(place, at: "X", &state)
            return true
        default: return false
        }
    }

    private static func walk(_ direction: GridDirection, _ state: inout CoroaState) -> Bool {
        let target = state.spot.point.moved(direction)
        let hasTurned = state.facing != direction
        state.facing = direction
        guard state.chart.size.contains(target) else {
            // Sair pela beira de uma vila.
            if case .passage(let place, let letter) = state.thing(at: state.spot.point) {
                enter(place, at: letter, &state)
                return true
            }
            return hasTurned
        }
        guard !state.isBlocked(target) else { return hasTurned }
        state.spot.point = target
        state.steps += 1
        if case .passage(let place, let letter) = state.thing(at: target) {
            enter(place, at: letter, &state)
            return true
        }
        meet(&state)
        return true
    }

    private static func enter(_ place: Place, at letter: Character, _ state: inout CoroaState) {
        state.spot = Spot(place: place, point: Atlas.chart(place).letters[letter]!)
        if place.isTown, !state.towns.contains(place) {
            state.towns.append(place)
            // Uma vila nova já serve de abrigo.
            state.haven = state.spot
        }
        if place.isTown { state.facing = .up }
        state.calm = max(state.calm, 6)
    }

    private static func drawCalm(_ state: inout CoroaState) {
        state.calm = (10 + state.random.int(below: 17)) * state.encounters.gap / 100
    }

    private static func meet(_ state: inout CoroaState) {
        let (place, point) = (state.spot.place, state.spot.point)
        let monsters = place.monsters(at: point)
        guard !monsters.isEmpty else { return }
        if state.incense > 0 {
            state.incense -= 1
            return
        }
        state.calm -= state.chart.tile(point) == .forest ? 2 : 1
        guard state.calm <= 0 else { return }
        let largest = min(place.largestGroup(at: point), state.party.count + (state.party[0].level >= 6 ? 1 : 0))
        // Grupos do meio são os mais comuns.
        let count = max(1, (state.random.int(below: largest) + state.random.int(below: largest) + 2) / 2)
        let group = (0..<count).map { _ in state.random.element(of: monsters)! }
        drawCalm(&state)
        state = Arena.begin(group, bossAt: nil, in: state)
    }

    private static func interact(_ state: inout CoroaState) -> Bool {
        let front = state.spot.point.moved(state.facing)
        guard let thing = state.thing(at: front) else {
            // Em cima de uma escada, entra nela.
            guard case .passage(let place, let letter) = state.thing(at: state.spot.point) else { return false }
            enter(place, at: letter, &state)
            return true
        }
        func say(_ speaker: String?, _ pages: [String], _ next: Message.Next = .field) {
            state.scene = .message(Message(speaker: speaker, pages: pages, next: next))
        }
        switch thing {
        case .passage: return walk(state.facing, &state)
        case .chest(let loot):
            guard !state.isSolved(front) else { return false }
            state.marks.insert(Chart.mark(state.spot.place, front))
            say(nil, ["O baú tinha \(receive(loot, &state))!"])
        case .lever:
            guard !state.isSolved(front) else { return false }
            state.marks.insert(Chart.mark(state.spot.place, front))
            say(nil, ["A alavanca desce com um estalo. Em algum lugar deste andar, uma grade se abre."])
        case .gate: say(nil, ["Uma grade de ferro fecha a passagem. Deve haver uma alavanca neste andar."])
        case .spring:
            settle(&state)
            say(nil, ["A água da fonte brilha. O grupo recupera toda a vida e a energia.",
                      "Se vocês caírem, voltam para cá."])
        case .boss(let boss): say(nil, Story.bossGreeting(boss), .battle(boss, front))
        case .barrier(_, let text): say(nil, text)
        case .person(let person): talk(to: person, &state)
        }
        return true
    }

    private static func receive(_ loot: Loot, _ state: inout CoroaState) -> String {
        switch loot {
        case .gold(let amount):
            state.gold += amount
            return "\(amount) moedas"
        case .item(let item, let count):
            state.add(item, count)
            return count == 1 ? item.name.lowercased() : "\(count) × \(item.name.lowercased())"
        }
    }

    private static func talk(to person: Person, _ state: inout CoroaState) {
        let line = person.line(for: state.marks)
        var pages = line.pages
        switch line.effect {
        case .inn(let price):
            state.scene = .inn(Inn(keeper: person.name, greeting: pages[0], price: price))
            return
        case .shop(let items):
            state.scene = .shop(Shop(keeper: person.name, greeting: pages[0], items: items))
            return
        case .give(let loot, let mark):
            state.marks.insert(mark)
            pages.append("O grupo recebeu \(receive(loot, &state)).")
        case .join(let kind):
            // Chega no nível de quem já está na estrada, para não ficar para trás.
            let level = max(kind == .bento ? 6 : 11, state.party.map(\.level).min()!)
            state.party.append(Hero(kind, level: level))
            state.marks.insert(Mark.joined(kind))
            pages.append("\(kind.name) entrou no grupo!")
        case nil: break
        }
        state.scene = .message(Message(speaker: person.name, pages: pages))
    }

    /// Descansar recupera todos e marca o lugar para onde voltar.
    private static func settle(_ state: inout CoroaState) {
        for index in state.party.indices { state.party[index].restore() }
        state.haven = state.spot
    }

    private static func proceed(_ message: Message, _ state: inout CoroaState) {
        switch message.next {
        case .field: state.scene = .field
        case .ending: state.scene = .ended
        case .battle(let boss, let point): state = Arena.begin([boss], bossAt: point, in: state)
        }
    }

    // MARK: Bolsa

    private static func equip(_ kind: HeroKind, _ slot: GearSlot, _ item: Item?, _ state: inout CoroaState) -> Bool {
        guard let index = state.party.firstIndex(where: { $0.kind == kind }), state.party[index][slot] != item else { return false }
        if let item {
            guard item.slot == slot, item.fits(kind), state.count(item) > 0 else { return false }
            state.add(item, -1)
        }
        if let old = state.party[index][slot] { state.add(old) }
        state.party[index][slot] = item
        return true
    }

    private static func use(_ item: Item, on kind: HeroKind?, _ state: inout CoroaState) -> Bool {
        guard state.count(item) > 0, item.worksOutside, let use = item.use else { return false }
        if use == .repel {
            state.incense = 120
            state.add(item, -1)
            return true
        }
        guard let index = state.party.firstIndex(where: { $0.kind == kind }) else { return false }
        let hero = state.party[index], stats = hero.stats
        switch use {
        case .heal(let amount):
            guard hero.life < stats.life else { return false }
            state.party[index].life = min(stats.life, hero.life + amount)
        case .energy(let amount):
            guard hero.energy < stats.energy else { return false }
            state.party[index].energy = min(stats.energy, hero.energy + amount)
        case .full:
            guard hero.life < stats.life || hero.energy < stats.energy else { return false }
            state.party[index].restore()
        case .cure, .revive, .travel, .repel, .burn: return false
        }
        state.add(item, -1)
        return true
    }

    private static func cast(_ skill: Skill, by caster: HeroKind, on kind: HeroKind?, _ state: inout CoroaState) -> Bool {
        let spec = skill.spec
        guard spec.worksOutside, let actor = state.party.firstIndex(where: { $0.kind == caster }),
              state.party[actor].skills.contains(skill), state.party[actor].energy >= spec.cost,
              let power = spec.heal else { return false }
        let targets = state.party.indices.filter { index in
            let hero = state.party[index]
            return hero.life < hero.stats.life && (spec.aim == .allies || hero.kind == kind)
        }
        guard !targets.isEmpty else { return false }
        state.party[actor].energy -= spec.cost
        let amount = Arena.healing(state.party[actor].stats, power)
        for index in targets { state.party[index].life = min(state.party[index].stats.life, state.party[index].life + amount) }
        return true
    }

    private static func inShop(_ move: Move, _ shop: Shop, _ state: inout CoroaState) -> Bool {
        switch move {
        case .leave: state.scene = .field
        case .buy(let item, let count):
            guard shop.items.contains(item), (1...99).contains(count), state.count(item) + count <= 99,
                  state.gold >= item.price * count else { return false }
            state.gold -= item.price * count
            state.add(item, count)
        case .sell(let item, let count):
            guard count > 0, state.count(item) >= count else { return false }
            state.gold += item.salePrice * count
            state.add(item, -count)
        // Dá para vestir o que se acabou de comprar.
        case .equip(let kind, let slot, let item): return equip(kind, slot, item, &state)
        default: return false
        }
        return true
    }

    // MARK: Fim de batalha

    private static func collect(_ outcome: Battle.Outcome, _ battle: Battle, _ state: inout CoroaState) {
        state.scene = .field
        switch outcome {
        case .fled:
            // Fora da batalha ninguém fica caído.
            for index in state.party.indices where state.party[index].isDown { state.party[index].life = 1 }
        case .lost:
            state.defeats += 1
            let lost = state.difficulty == .easy ? 0 : state.gold / 2
            state.gold -= lost
            state.spot = state.haven
            for index in state.party.indices { state.party[index].restore() }
            var pages = ["Tudo escurece... O grupo acorda em \(state.spot.place.name), a salvo."]
            if lost > 0 { pages.append(lost == 1 ? "Uma moeda ficou pelo caminho." : "\(lost) moedas ficaram pelo caminho.") }
            state.scene = .message(Message(speaker: nil, pages: pages))
        case .won:
            guard let point = battle.bossPoint else { return }
            state.marks.insert(Chart.mark(state.spot.place, point))
            let boss = battle.foes[0].kind
            var message = Message(speaker: nil, pages: [])
            if let shard = Mark.shard(of: boss) {
                state.marks.insert(shard)
                message = Message(speaker: nil, pages: Story.shardText(shard))
            } else if boss == .shadowKing {
                message = Message(speaker: nil, pages: Story.ending, next: .ending)
            } else {
                message = Message(speaker: nil, pages: boss == .dragon ? Story.dragon : Story.general)
            }
            state.scene = .message(message)
        }
    }
}

extension CoroaState {
    /// Lia sabe voltar e tem energia, ou há uma pena na bolsa.
    public var canTravel: Bool {
        count(.feather) > 0
            || party.contains { $0.skills.contains(.homeward) && $0.energy >= Skill.homeward.spec.cost }
    }
}
