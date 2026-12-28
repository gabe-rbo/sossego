import CoroaRules
import Observation
import SuiteCore
import SuiteUI
import SwiftUI

/// Uma linha de um menu.
struct Choice: Identifiable {
    let id: String
    var title: String
    var symbol: String?
    /// À direita: preço, quantidade ou custo.
    var trailing = ""
    /// Aparece embaixo quando a linha está marcada.
    var help = ""
    var isEnabled = true
    let action: () -> Void
}

/// Um menu inteiro. Os mesmos dados servem ao mouse, ao teclado e ao VoiceOver.
struct Sheet {
    var title: String
    var note = ""
    var choices: [Choice]
    var columns = 1
}

/// Onde o jogador está nos menus. Tudo é uma lista com uma linha marcada.
@MainActor @Observable
final class Console {
    enum Page: Equatable {
        // No mapa
        case menu, bag, bagTarget(Item), skills, skillTarget(HeroKind, Skill), gear, gearSlots(HeroKind)
        case gearItems(HeroKind, GearSlot), status, travel
        // Na loja
        case buy, sell, wear(Item)
        // Na batalha
        case battleSkills, battleBag, target(Pending)
    }

    /// Uma ordem à espera do alvo.
    enum Pending: Equatable {
        case attack
        case skill(Skill)
        case item(Item)

        var aim: Aim {
            switch self {
            case .attack: .foe
            case .skill(let skill): skill.spec.aim
            case .item(let item): item.aim
            }
        }

        func command(_ index: Int) -> Command {
            switch self {
            case .attack: .attack(index)
            case .skill(let skill): .skill(skill, index)
            case .item(let item): .item(item, index)
            }
        }
    }

    private(set) var pages: [Page] = []
    var cursor = 0
    /// Página da conversa.
    var line = 0
    /// Ataca sozinho até o jogador mandar parar.
    var isAuto = false
    /// Linha marcada em cada página de trás, para voltar a ela.
    private var cursors: [Int] = []

    var page: Page? { pages.last }

    func open(_ page: Page) {
        pages.append(page)
        cursors.append(cursor)
        cursor = 0
    }

    func back() {
        guard !pages.isEmpty else { return }
        pages.removeLast()
        cursor = cursors.removeLast()
    }

    func close() {
        pages = []
        cursors = []
        cursor = 0
    }

    func move(_ direction: GridDirection, in sheet: Sheet) {
        guard !sheet.choices.isEmpty else { return }
        let count = sheet.choices.count
        let step = switch direction {
        case .up: -sheet.columns
        case .down: sheet.columns
        case .left: -1
        case .right: 1
        }
        if sheet.columns == 1, direction == .left || direction == .right { return }
        let next = min(cursor, count - 1) + step
        if (0..<count).contains(next) { cursor = next }
        else if sheet.columns == 1 { cursor = next < 0 ? count - 1 : 0 }
        else if direction == .down, cursor / sheet.columns < (count - 1) / sheet.columns { cursor = count - 1 }
    }
}

// MARK: Menus

/// Monta o menu da vez a partir da posição.
@MainActor
struct SheetBuilder {
    let state: CoroaState
    let console: Console
    let play: (CoroaRules.Move) -> Void

    var sheet: Sheet? {
        switch state.scene {
        case .message, .ended: nil
        case .field: console.page.map(field)
        case .shop(let shop): self.shop(shop)
        case .inn(let inn): self.inn(inn)
        case .battle(let battle): self.battle(battle)
        }
    }

    // MARK: Mapa

    private func field(_ page: Console.Page) -> Sheet {
        switch page {
        case .bag: return bag()
        case .bagTarget(let item):
            return Sheet(title: item.name, note: "\(item.text) Você tem \(state.count(item)).", choices: state.party.map { hero in
                heroChoice(hero, move: .use(item, hero.kind)) {
                    play(.use(item, hero.kind))
                    if state.count(item) <= 1 { console.back() }
                }
            })
        case .skills: return skills()
        case .skillTarget(let caster, let skill):
            return Sheet(title: skill.name, note: "\(caster.name) gasta \(skill.spec.cost) de energia.", choices: state.party.map { hero in
                heroChoice(hero, move: .cast(skill, by: caster, on: hero.kind)) { play(.cast(skill, by: caster, on: hero.kind)) }
            })
        case .gear:
            return Sheet(title: "Equipamento", choices: state.party.map { hero in
                Choice(id: hero.kind.rawValue, title: hero.kind.name, symbol: symbol(hero.kind),
                       trailing: GearSlot.allCases.map { hero[$0]?.name ?? "nada" }.joined(separator: " · ")) { console.open(.gearSlots(hero.kind)) }
            })
        case .gearSlots(let kind):
            let hero = state.hero(kind)!
            return Sheet(title: kind.name, note: summary(hero), choices: GearSlot.allCases.map { slot in
                Choice(id: slot.rawValue, title: slot.name, symbol: symbol(slot), trailing: hero[slot]?.name ?? "Nada",
                       help: hero[slot]?.text ?? "") { console.open(.gearItems(kind, slot)) }
            })
        case .gearItems(let kind, let slot): return gearItems(kind, slot)
        case .status:
            return Sheet(title: "Estado do grupo", note: [counted(state.battles, "batalha", "batalhas"), counted(state.steps, "passo", "passos"),
                                counted(state.defeats, "queda", "quedas")].joined(separator: " · "),
                         choices: state.party.map { hero in
                Choice(id: hero.kind.rawValue, title: "\(hero.kind.name), \(hero.kind.role.lowercased())", symbol: symbol(hero.kind),
                       trailing: "Nível \(hero.level)", help: status(hero)) {}
            })
        case .travel:
            return Sheet(title: "Viajar", note: "Voltar na hora a uma vila conhecida.", choices: state.towns.map { town in
                Choice(id: town.rawValue, title: town.name, symbol: "house", trailing: town == state.spot.place ? "Vocês estão aqui" : "",
                       isEnabled: town != state.spot.place && state.canTravel) {
                    console.close()
                    play(.travel(town))
                }
            })
        default: return menu()
        }
    }

    private func menu() -> Sheet {
        let hasWay = state.canTravel
        return Sheet(title: "Menu", note: "\(counted(state.gold, "moeda", "moedas")) · \(state.shards) de 3 pedaços da coroa", choices: [
            Choice(id: "bag", title: "Bolsa", symbol: "bag", help: "Usar ervas, poções e outras coisas.") { console.open(.bag) },
            Choice(id: "skills", title: "Técnicas", symbol: "sparkles", help: "Curar o grupo fora da batalha.") { console.open(.skills) },
            Choice(id: "gear", title: "Equipamento", symbol: "shield", help: "Trocar armas, proteções e amuletos.") { console.open(.gear) },
            Choice(id: "status", title: "Estado do grupo", symbol: "person.3", help: "Atributos e experiência.") { console.open(.status) },
            Choice(id: "travel", title: "Viajar", symbol: "bird",
                   help: hasWay ? "Voltar a uma vila conhecida." : "Precisa de uma pena de regresso ou da técnica Regresso, de Lia.",
                   isEnabled: hasWay) { console.open(.travel) },
            Choice(id: "close", title: "Fechar", symbol: "xmark") { console.close() },
        ])
    }

    private func bag() -> Sheet {
        let choices = state.bag.map { stack in
            let item = stack.item
            return Choice(id: item.rawValue, title: item.name, symbol: symbol(item), trailing: "× \(stack.count)",
                          help: item.slot != nil ? "\(item.text) Use em Equipamento." : item.worksOutside ? item.text : "\(item.text) Só na batalha.",
                          isEnabled: item.worksOutside) {
                switch item.use {
                case .travel: console.open(.travel)
                case .repel: play(.use(item, nil))
                default: console.open(.bagTarget(item))
                }
            }
        }
        let calm = state.incense > 0 ? "Incenso por mais \(counted(state.incense, "passo", "passos"))." : ""
        return Sheet(title: "Bolsa", note: choices.isEmpty ? "Não há nada aqui." : calm, choices: choices)
    }

    private func skills() -> Sheet {
        let choices = state.party.flatMap { hero in
            hero.skills.filter(\.spec.worksOutside).map { skill in
                Choice(id: skill.rawValue, title: skill.name, symbol: "sparkles", trailing: "\(hero.kind.name) · \(skill.spec.cost) de \(hero.energy)",
                       help: skill.spec.text, isEnabled: hero.energy >= skill.spec.cost) {
                    if skill == .homeward { console.open(.travel) }
                    else if skill.spec.aim == .allies { play(.cast(skill, by: hero.kind, on: nil)) }
                    else { console.open(.skillTarget(hero.kind, skill)) }
                }
            }
        }
        return Sheet(title: "Técnicas", note: choices.isEmpty ? "Ninguém tem ainda uma técnica que sirva fora da batalha." : "", choices: choices)
    }

    private func gearItems(_ kind: HeroKind, _ slot: GearSlot) -> Sheet {
        let hero = state.hero(kind)!
        var choices = state.bag.filter { $0.item.slot == slot && $0.item.fits(kind) }.map { stack in
            Choice(id: stack.item.rawValue, title: stack.item.name, symbol: symbol(slot), trailing: change(hero, to: stack.item),
                   help: stack.item.text) {
                console.back()
                play(.equip(kind, slot, stack.item))
            }
        }
        if let worn = hero[slot] {
            choices.append(Choice(id: "nada", title: "Tirar \(worn.name.lowercased())", symbol: "minus.circle") {
                console.back()
                play(.equip(kind, slot, nil))
            })
        }
        return Sheet(title: "\(slot.name) de \(kind.name)", note: choices.isEmpty ? "Não há nada na bolsa que sirva." : "Agora: \(hero[slot]?.name ?? "nada").",
                     choices: choices)
    }

    /// Escolher alguém para receber cura ou energia.
    private func heroChoice(_ hero: Hero, move: CoroaRules.Move, action: @escaping () -> Void) -> Choice {
        let stats = hero.stats
        return Choice(id: hero.kind.rawValue, title: hero.kind.name, symbol: symbol(hero.kind),
                      trailing: "Vida \(hero.life)/\(stats.life) · Energia \(hero.energy)/\(stats.energy)",
                      isEnabled: CoroaRules.applying(move, to: state) != nil, action: action)
    }

    // MARK: Vila

    private func inn(_ inn: Inn) -> Sheet {
        Sheet(title: inn.keeper, note: "\(inn.greeting) Vocês têm \(state.gold.formatted(.number.locale(.init(identifier: "pt_BR")))).", choices: [
            Choice(id: "rest", title: "Passar a noite", symbol: "bed.double", trailing: "\(inn.price) moedas",
                   help: state.gold < inn.price ? "Faltam moedas." : "Recupera todos. Quem cair volta para cá.",
                   isEnabled: state.gold >= inn.price) { play(.rest) },
            Choice(id: "leave", title: "Agora não", symbol: "xmark") { play(.leave) },
        ])
    }

    private func shop(_ shop: Shop) -> Sheet {
        let gold = "Vocês têm \(counted(state.gold, "moeda", "moedas"))."
        switch console.page {
        case .buy:
            return Sheet(title: "Comprar", note: gold, choices: shop.items.map { item in
                let owned = state.count(item)
                return Choice(id: item.rawValue, title: item.name, symbol: symbol(item), trailing: "\(item.price)",
                              help: "\(item.text) \(comparison(item))\(owned > 0 ? " Na bolsa: \(owned)." : "")",
                              isEnabled: state.gold >= item.price && owned < 99) {
                    play(.buy(item, 1))
                    if item.slot != nil { console.open(.wear(item)) }
                }
            })
        case .wear(let item):
            var choices = state.party.filter { item.fits($0.kind) }.map { hero in
                Choice(id: hero.kind.rawValue, title: "Equipar em \(hero.kind.name)", symbol: symbol(hero.kind), trailing: change(hero, to: item),
                       isEnabled: state.count(item) > 0) {
                    console.back()
                    play(.equip(hero.kind, item.slot!, item))
                }
            }
            choices.append(Choice(id: "keep", title: "Guardar na bolsa", symbol: "bag") { console.back() })
            return Sheet(title: item.name, note: "Comprado! Vai usar agora?", choices: choices)
        case .sell:
            return Sheet(title: "Vender", note: state.bag.isEmpty ? "A bolsa está vazia." : gold, choices: state.bag.map { stack in
                Choice(id: stack.item.rawValue, title: "\(stack.item.name) × \(stack.count)", symbol: symbol(stack.item),
                       trailing: "\(stack.item.salePrice)", help: stack.item.text) { play(.sell(stack.item, 1)) }
            })
        default:
            return Sheet(title: shop.keeper, note: "\(shop.greeting) \(gold)", choices: [
                Choice(id: "buy", title: "Comprar", symbol: "cart") { console.open(.buy) },
                Choice(id: "sell", title: "Vender", symbol: "dollarsign.circle") { console.open(.sell) },
                Choice(id: "leave", title: "Sair", symbol: "xmark") { play(.leave) },
            ])
        }
    }

    // MARK: Batalha

    private func battle(_ battle: Battle) -> Sheet? {
        if let outcome = battle.outcome { return end(outcome, battle) }
        guard let turn = battle.turn else { return nil }
        let hero = state.party[turn]
        func give(_ pending: Console.Pending) {
            switch pending.aim {
            case .foe, .ally, .fallen: console.open(.target(pending))
            default:
                switch pending {
                case .skill(let skill): play(.fight(.skill(skill, nil)))
                case .item(let item): play(.fight(.item(item, nil)))
                case .attack: break
                }
            }
        }
        switch console.page {
        case .battleSkills:
            return Sheet(title: "\(hero.kind.name) · técnicas", choices: hero.skills.filter(\.spec.worksInBattle).map { skill in
                Choice(id: skill.rawValue, title: skill.name, trailing: skill.spec.cost > 0 ? "\(skill.spec.cost)" : "", help: skill.spec.text,
                       isEnabled: state.canUse(skill) && (skill.spec.aim != .fallen || state.party.contains(where: \.isDown))) { give(.skill(skill)) }
            }, columns: 2)
        case .battleBag:
            let items = state.bag.filter(\.item.worksInBattle)
            return Sheet(title: "Bolsa", note: items.isEmpty ? "Não há nada para usar agora." : "", choices: items.map { stack in
                Choice(id: stack.item.rawValue, title: stack.item.name, trailing: "× \(stack.count)", help: stack.item.text,
                       isEnabled: stack.item.aim != .fallen || state.party.contains(where: \.isDown)) { give(.item(stack.item)) }
            }, columns: 2)
        case .target(let pending):
            let names = Names(state.party, battle.foes.map(\.kind))
            if pending.aim == .foe {
                return Sheet(title: "Em quem?", choices: battle.foes.indices.filter { battle.foes[$0].life > 0 }.map { index in
                    Choice(id: "foe\(index)", title: names[.foe(index)]) { play(.fight(pending.command(index))) }
                }, columns: 2)
            }
            return Sheet(title: "Em quem?", choices: state.party.indices.filter { state.party[$0].isDown == (pending.aim == .fallen) }.map { index in
                Choice(id: "hero\(index)", title: names[.hero(index)], trailing: "\(state.party[index].life)/\(state.party[index].stats.life)") {
                    play(.fight(pending.command(index)))
                }
            }, columns: 2)
        default:
            return Sheet(title: "Vez de \(hero.kind.name)", choices: [
                Choice(id: "attack", title: "Atacar", symbol: "burst", help: "Um golpe comum.") {
                    let standing = battle.foes.indices.filter { battle.foes[$0].life > 0 }
                    if standing.count == 1 { play(.fight(.attack(standing[0]))) } else { give(.attack) }
                },
                Choice(id: "skills", title: "Técnicas", symbol: "sparkles", help: "Magias e golpes que gastam energia.") { console.open(.battleSkills) },
                Choice(id: "bag", title: "Bolsa", symbol: "bag", help: "Usar um item.") { console.open(.battleBag) },
                Choice(id: "defend", title: "Defender", symbol: "shield", help: "Metade do dano até o próximo turno.") { play(.fight(.defend)) },
                Choice(id: "auto", title: "Automático", symbol: "forward", help: battle.isBoss ? "Não contra um chefe." : state.isFitForAuto ? "Todos atacam até alguém se ferir ou você apertar algo."
                           : "Alguém está com menos de um terço da vida.",
                       isEnabled: !battle.isBoss && state.isFitForAuto) {
                    console.isAuto = true
                },
                Choice(id: "flee", title: "Fugir", symbol: "figure.run", help: battle.isBoss ? "Não dá para fugir daqui." : "Pode falhar.",
                       isEnabled: !battle.isBoss) { play(.fight(.flee)) },
            ], columns: 2)
        }
    }

    private func end(_ outcome: Battle.Outcome, _ battle: Battle) -> Sheet {
        var title = "O grupo caiu", lines: [String] = ["Mas esta história não acaba aqui."]
        switch outcome {
        case .fled: (title, lines) = ("Escaparam!", ["O grupo volta para a estrada."])
        case .lost: break
        case .won(let spoils):
            title = "Vitória!"
            lines = ["\(spoils.experience) de experiência e \(spoils.gold) moedas."]
            if !spoils.items.isEmpty { lines.append("Achado: \(spoils.items.map { $0.name.lowercased() }.joined(separator: ", ")).") }
            for up in spoils.levelUps {
                let learned = up.skills.isEmpty ? "" : " Aprendeu \(up.skills.map(\.name).joined(separator: ", "))."
                lines.append("\(up.hero.name) subiu para o nível \(up.level)!\(learned)")
            }
        }
        return Sheet(title: title, note: lines.joined(separator: "\n"), choices: [Choice(id: "go", title: "Continuar", symbol: "arrow.right") { play(.collect) }])
    }

    // MARK: Textos

    private func status(_ hero: Hero) -> String {
        let stats = hero.stats
        let next = hero.level == Hero.topLevel ? "Nível máximo." : "Para o próximo nível: \((Hero.needed(at: hero.level) - hero.experience).formatted(.number.locale(.init(identifier: "pt_BR")))) de experiência."
        return "Vida \(hero.life)/\(stats.life) · Energia \(hero.energy)/\(stats.energy)\n\(summary(hero))\n\(next)"
    }

    private func summary(_ hero: Hero) -> String {
        let stats = hero.stats
        return "Força \(stats.attack) · Defesa \(stats.defense) · Magia \(stats.magic) · Espírito \(stats.spirit) · Agilidade \(stats.agility)"
    }

    /// Diferença nos atributos ao trocar o que o herói usa.
    private func change(_ hero: Hero, to item: Item) -> String {
        guard let slot = item.slot else { return "" }
        if hero[slot] == item { return "em uso" }
        let old = hero[slot]?.bonus ?? .zero, new = item.bonus
        let parts = [("força", new.attack - old.attack), ("defesa", new.defense - old.defense), ("magia", new.magic - old.magic),
                     ("espírito", new.spirit - old.spirit), ("agilidade", new.agility - old.agility), ("vida", new.life - old.life),
                     ("energia", new.energy - old.energy)].filter { $0.1 != 0 }
        return parts.isEmpty ? "igual" : parts.prefix(2).map { "\($0.0) \($0.1 > 0 ? "+" : "−")\(abs($0.1))" }.joined(separator: ", ")
    }

    private func comparison(_ item: Item) -> String {
        guard item.slot != nil else { return "" }
        return state.party.filter { item.fits($0.kind) }.map { "\($0.kind.name): \(change($0, to: item))." }.joined(separator: " ")
    }

    private func symbol(_ hero: HeroKind) -> String {
        switch hero {
        case .tome: "shield.lefthalf.filled"
        case .lia: "flame"
        case .bento: "sun.max"
        case .nina: "bolt"
        }
    }

    private func symbol(_ slot: GearSlot) -> String {
        switch slot {
        case .weapon: "wand.and.rays"
        case .armor: "shield"
        case .charm: "circle.hexagongrid"
        }
    }

    private func symbol(_ item: Item) -> String {
        if let slot = item.slot { return symbol(slot) }
        return switch item.use {
        case .heal, .cure: "leaf"
        case .energy: "drop"
        case .full: "star"
        case .revive: "heart"
        case .travel: "bird"
        case .repel: "smoke"
        case .burn: "flame"
        case nil: "bag"
        }
    }
}

extension CoroaState {
    /// Ninguém corre risco se todos só atacarem.
    var isFitForAuto: Bool { party.allSatisfy { $0.life * 3 > $0.stats.life } }
}
