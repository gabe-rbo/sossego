import SuiteCore

/// Marcas da história.
public enum Mark {
    public static let ruby = "rubi"
    public static let sapphire = "safira"
    public static let emerald = "esmeralda"
    static let blessing = "conselho"
    static let compass = "marinheiro"

    /// Os três pedaços da coroa.
    public static let shards = [ruby, sapphire, emerald]

    static func shard(of boss: Monster) -> String? {
        switch boss {
        case .golem: ruby
        case .seaSerpent: sapphire
        case .griffin: emerald
        default: nil
        }
    }

    static func joined(_ hero: HeroKind) -> String { "entrou.\(hero.rawValue)" }
}

public enum Atlas {
    public static func chart(_ place: Place) -> Chart { charts[place]! }

    private static let charts: [Place: Chart] = [
        .world: Chart(.world, Charts.world, [
            "1": .passage(.village, "X"), "2": .passage(.harbor, "X"), "3": .passage(.mountain, "X"),
            "4": .passage(.ruins1, "X"), "5": .passage(.cave1, "X"), "6": .passage(.tower1, "X"),
            "7": .passage(.castle1, "X"), "8": .passage(.lair, "X"),
            "B": .barrier(needs: [Mark.ruby], text: [
                "Guarda da ponte: Alto lá! Do outro lado há bandoleiros, e só passa quem prova que sabe lutar.",
                "Dizem que um pedaço da coroa está nas ruínas do bosque, a norte da Vila do Riacho. Traga-o, e a ponte "
                    + "é sua.",
            ]),
            "R": .barrier(needs: [Mark.sapphire], text: [
                "Pedras fecham a passagem da serra.",
                "Um mineiro limpa a testa: Vou abrir caminho, mas sem a luz da safira ninguém enxerga a trilha. Ela está "
                    + "na Gruta da maré, a leste do Porto das Velas.",
            ]),
            "S": .barrier(needs: Mark.shards, text: [
                "Um selo escuro fecha o caminho do castelo. Há três encaixes vazios nele.",
                "Só a coroa inteira pode abrir o selo.",
            ]),
        ]),
        .village: Chart(.village, Charts.village, [
            "X": .passage(.world, "1"), "1": .chest(.item(.herb, 3)),
            "I": .person(Story.innkeeper("Dona Zefa", price: 6)),
            "M": .person(Story.merchant("Seu Olavo", [.herb, .bitterHerb, .feather, .salts])),
            "A": .person(Story.smith("Mestre Brás", [.ironSword, .oakStaff, .chain, .vest])),
            "E": .person(Story.elder), "C": .person(Story.villageChild), "V": .person(Story.villageWoman),
            "K": .person(Story.villageGuard),
        ]),
        .harbor: Chart(.harbor, Charts.harbor, [
            "X": .passage(.world, "2"), "1": .chest(.item(.clearWater, 2)),
            "I": .person(Story.innkeeper("Dona Marina", price: 20)),
            "M": .person(Story.merchant("Rosa", [.herb, .potion, .bitterHerb, .clearWater, .salts, .feather, .incense,
                                                 .fireFlask])),
            "A": .person(Story.smith("Ferreiro Caetano", [.steelSword, .coralStaff, .tideMace, .seaDagger, .plate,
                                                          .seaCape, .vigorRing])),
            "E": .person(Story.harborElder), "C": .person(Story.harborChild), "V": .person(Story.harborWoman),
            "K": .person(Story.sailor), "H": .person(Story.bento),
        ]),
        .mountain: Chart(.mountain, Charts.mountain, [
            "X": .passage(.world, "3"), "1": .chest(.item(.potion, 3)),
            "I": .person(Story.innkeeper("Seu Anselmo", price: 45)),
            "M": .person(Story.merchant("Irene", [.potion, .bitterHerb, .clearWater, .salts, .feather, .incense,
                                                  .fireFlask])),
            "A": .person(Story.smith("Mestra Ilda", [.silverSword, .crystalStaff, .silverMace, .frostDagger,
                                                     .silverPlate, .furCape, .swiftBoots, .clearAmulet])),
            "E": .person(Story.mountainElder), "C": .person(Story.mountainChild), "V": .person(Story.mountainWoman),
            "K": .person(Story.miner), "T": .person(Story.nina),
        ]),
        .ruins1: Chart(.ruins1, Charts.ruins1, [
            "X": .passage(.world, "4"), "U": .passage(.ruins2, "D"),
            "1": .chest(.item(.potion, 1)), "2": .chest(.gold(80)), "3": .chest(.item(.ironSword, 1)),
        ]),
        .ruins2: Chart(.ruins2, Charts.ruins2, [
            "D": .passage(.ruins1, "U"), "L": .lever, "G": .gate, "F": .spring, "B": .boss(.golem),
            "1": .chest(.item(.clearWater, 2)), "2": .chest(.item(.vest, 1)),
        ]),
        .cave1: Chart(.cave1, Charts.cave1, [
            "X": .passage(.world, "5"), "U": .passage(.cave2, "D"),
            "1": .chest(.item(.potion, 2)), "2": .chest(.gold(260)), "3": .chest(.item(.seaCape, 1)),
            "4": .chest(.item(.salts, 2)),
        ]),
        .cave2: Chart(.cave2, Charts.cave2, [
            "D": .passage(.cave1, "U"), "L": .lever, "G": .gate, "F": .spring, "B": .boss(.seaSerpent),
            "1": .chest(.item(.tideMace, 1)), "2": .chest(.item(.fireFlask, 2)), "3": .chest(.item(.sageMedal, 1)),
        ]),
        .tower1: Chart(.tower1, Charts.tower1, [
            "X": .passage(.world, "6"), "U": .passage(.tower2, "D"),
            "1": .chest(.item(.clearWater, 2)), "2": .chest(.gold(420)), "3": .chest(.item(.potion, 2)),
        ]),
        .tower2: Chart(.tower2, Charts.tower2, [
            "D": .passage(.tower1, "U"), "U": .passage(.tower3, "D"), "L": .lever, "G": .gate,
            "1": .chest(.item(.silverPlate, 1)), "2": .chest(.item(.elixir, 1)), "3": .chest(.gold(380)),
        ]),
        .tower3: Chart(.tower3, Charts.tower3, [
            "D": .passage(.tower2, "U"), "F": .spring, "B": .boss(.griffin),
            "1": .chest(.item(.crystalStaff, 1)), "2": .chest(.item(.frostDagger, 1)),
        ]),
        .castle1: Chart(.castle1, Charts.castle1, [
            "X": .passage(.world, "7"), "U": .passage(.castle2, "D"), "L": .lever, "G": .gate,
            "1": .chest(.item(.runePlate, 1)), "2": .chest(.item(.starStaff, 1)), "3": .chest(.item(.potion, 3)),
        ]),
        .castle2: Chart(.castle2, Charts.castle2, [
            "D": .passage(.castle1, "U"), "U": .passage(.castle3, "D"), "L": .lever, "G": .gate,
            "B": .boss(.boneGeneral),
            "1": .chest(.item(.shadowDagger, 1)), "2": .chest(.item(.sunMace, 1)), "3": .chest(.item(.runeSword, 1)),
            "4": .chest(.item(.starCape, 1)),
        ]),
        .castle3: Chart(.castle3, Charts.castle3, [
            "D": .passage(.castle2, "U"), "F": .spring, "B": .boss(.nerval),
            "1": .chest(.item(.elixir, 1)), "2": .chest(.item(.runePlate, 1)), "3": .chest(.item(.starCape, 1)),
        ]),
        .lair: Chart(.lair, Charts.lair, [
            "X": .passage(.world, "8"), "F": .spring, "B": .boss(.dragon),
            "1": .chest(.item(.dawnSword, 1)), "2": .chest(.gold(3000)),
        ]),
    ]
}
