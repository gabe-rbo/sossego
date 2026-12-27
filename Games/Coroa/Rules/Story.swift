/// Quem mora no reino e o que diz.
enum Story {
    static let opening = [
        "Há três noites, o feiticeiro Nerval invadiu a festa do rei Duarte e partiu a coroa de Montalva em três pedaços.",
        "Sem ela, o rei dorme e não acorda, e os monstros voltaram às estradas.",
        "Tomé, aprendiz da guarda, e Lia, que estuda magia, estão na Vila do Riacho. O ancião quer falar com eles.",
    ]

    static let ending = [
        "A sombra se desfaz, e a manhã entra pelas janelas do castelo.",
        "Os três pedaços se juntam sozinhos. No palácio de Montalva, o rei Duarte abre os olhos.",
        "Tomé, Lia, Bento e Nina voltam para casa pela estrada, sem nenhum monstro à vista.",
    ]

    static func shardText(_ mark: String) -> [String] {
        switch mark {
        case Mark.ruby: ["Entre as pedras do guardião brilha um rubi: é o primeiro pedaço da coroa!",
                         "O guarda da ponte, a leste da Vila do Riacho, vai querer ver isto."]
        case Mark.sapphire: ["A serpente some na água e deixa uma safira: o segundo pedaço da coroa!",
                             "Com a luz dela, dá para seguir a trilha da serra, ao norte do Porto das Velas."]
        default: ["No ninho do grifo está a esmeralda: a coroa está inteira outra vez!",
                  "O selo do castelo de Nerval, no meio do reino, já pode ser aberto. O caminho começa a oeste dele."]
        }
    }

    static let general = ["O general cai em pedaços. A escada atrás dele leva a Nerval."]
    static let dragon = ["O dragão fecha os olhos, satisfeito: Faz cem anos que ninguém me vencia. O tesouro é de vocês."]
    static let shadowRises = "Nerval cai, mas a sombra dele se levanta!"

    static func bossGreeting(_ boss: Monster) -> [String] {
        switch boss {
        case .golem: ["As pedras da parede se juntam e formam um gigante."]
        case .seaSerpent: ["A água sobe. Dois olhos amarelos aparecem no escuro."]
        case .griffin: ["Um grito corta o vento, e o grifo pousa diante do ninho."]
        case .boneGeneral: ["General de ossos: Cem batalhas, nenhuma derrota. Vocês serão a de número cento e um."]
        case .nerval: ["Nerval: Então a coroa voltou inteira até mim. Obrigado pelo trabalho.",
                       "Nerval: Agora ajoelhem, ou durmam como o seu rei."]
        case .dragon: ["Dragão ancião: Mortais no meu sono. Que sejam fortes, pelo menos."]
        default: []
        }
    }

    // MARK: Serviços

    static func innkeeper(_ name: String, price: Int) -> Person {
        Person(name: name, look: .innkeeper, lines: [
            .init(pages: ["Uma cama quente custa \(price) moedas. Querem passar a noite?"], effect: .inn(price: price)),
        ])
    }

    static func merchant(_ name: String, _ items: [Item]) -> Person {
        Person(name: name, look: .merchant, lines: [
            .init(pages: ["Remédios e coisas de viagem! O que vai ser?"], effect: .shop(items)),
        ])
    }

    static func smith(_ name: String, _ items: [Item]) -> Person {
        Person(name: name, look: .smith, lines: [
            .init(pages: ["Aço bom não falta aqui. Podem olhar."], effect: .shop(items)),
        ])
    }

    // MARK: Vila do Riacho

    static let elder = Person(name: "Ancião Firmino", look: .elder, lines: [
        .init(pages: [
            "Que bom que vieram. Nerval escondeu os três pedaços da coroa, cada um com um guardião.",
            "O primeiro está nas ruínas do bosque, ao norte daqui. Fiquem fortes por perto antes de entrar lá.",
            "Levem estas moedas. Mestre Brás e Seu Olavo vão ajudar vocês a se preparar.",
        ], effect: .give(.gold(120), mark: Mark.blessing)),
        .init(needs: [Mark.blessing], pages: [
            "As ruínas ficam ao norte, um pouco a leste, depois do bosque. O guardião de lá é feito de pedra: gelo racha pedra.",
            "Durmam na pousada sempre que precisarem.",
        ]),
        .init(needs: [Mark.ruby], pages: [
            "O rubi! Então ainda há esperança. Atravessem a ponte a leste e procurem o Porto das Velas.",
        ]),
        .init(needs: Mark.shards, pages: [
            "A coroa inteira... Eu sabia. O castelo de Nerval fica no meio do reino, e o caminho começa a oeste dele, "
                + "perto da nossa vila.",
            "Cuidado: dizem que Nerval guarda a sombra dele para o fim. Ela odeia a luz.",
        ]),
    ])

    static let villageChild = Person(name: "Pedrinho", look: .child, lines: [
        .init(pages: ["As gosmas têm medo de fogo! A Lia sabe fazer fogo com a mão, eu já vi."]),
        .init(needs: [Mark.ruby], pages: ["Vocês venceram o gigante de pedra? Quando eu crescer, vou junto!"]),
    ])

    static let villageWoman = Person(name: "Dona Cida", look: .woman, lines: [
        .init(pages: ["Quem cai em batalha acorda no último lugar onde descansou, mas perde metade das moedas. "
            + "Gastem antes de se arriscar!"]),
    ])

    static let villageGuard = Person(name: "Guarda Rui", look: .guardian, lines: [
        .init(pages: ["Nos campos perto da vila só há bichos fracos. Dentro do bosque eles aparecem mais."]),
        .init(needs: [Mark.ruby], pages: ["A ponte para o leste está aberta. Do outro lado, os caranguejos têm casco duro: "
            + "usem magia."]),
    ])

    // MARK: Porto das Velas

    static let bento = Person(name: "Bento", look: .hero(.bento), lines: [
        .init(pages: [
            "Eu cuidava do templo da gruta, até a serpente me expulsar de lá.",
            "Se vocês vão enfrentá-la, me deixem ir junto. Sei curar feridas e bater com um porrete.",
        ], effect: .join(.bento)),
    ])

    static let harborElder = Person(name: "Capitão Teodoro", look: .elder, lines: [
        .init(pages: ["Nenhum barco sai desde que a serpente chegou. Ela mora na Gruta da maré, a nordeste daqui.",
                      "Um rapaz do templo está perto da fonte, louco para voltar lá. Falem com ele."]),
        .init(needs: [Mark.sapphire], pages: ["O mar está calmo outra vez! A trilha para a Serra Fria fica ao norte, passando "
            + "a gruta."]),
    ])

    static let harborChild = Person(name: "Lulu", look: .child, lines: [
        .init(pages: ["Quando cai raio no mar, os peixes todos somem. Bicho do mar odeia raio!"]),
    ])

    static let harborWoman = Person(name: "Dona Graça", look: .woman, lines: [
        .init(pages: ["Com uma pena de regresso, vocês voltam na hora a qualquer vila que já conhecem."]),
    ])

    static let sailor = Person(name: "Marujo Tito", look: .sailor, lines: [
        .init(pages: ["Achei isto na rede e não sei para que serve. Fiquem com ele!"],
              effect: .give(.item(.incense, 2), mark: Mark.compass)),
        .init(needs: [Mark.compass], pages: ["Incenso afasta os monstros por um tempo. Bom para quem já está cansado."]),
    ])

    // MARK: Serra Fria

    static let nina = Person(name: "Nina", look: .hero(.nina), lines: [
        .init(pages: [
            "Vocês são os da coroa? O grifo levou para a torre tudo o que eu tinha roubado. Quer dizer, juntado.",
            "Sou rápida e sei achar o bolso dos outros. Vamos fazer uma visita a ele.",
        ], effect: .join(.nina)),
    ])

    static let mountainElder = Person(name: "Avó Benedita", look: .elder, lines: [
        .init(pages: ["O grifo vive no alto da Torre dos ventos, a oeste. Cresceu na tormenta, raio não faz nada nele. "
            + "Mas o frio pesa nas asas."]),
        .init(needs: [Mark.emerald], pages: [
            "Com a coroa inteira, o selo de Nerval não resiste. Vão pela estrada a oeste do castelo dele.",
            "E, se quiserem uma prova maior, há um dragão numa toca a noroeste. Ele só respeita quem é muito forte.",
        ]),
    ])

    static let mountainChild = Person(name: "Zeca", look: .child, lines: [
        .init(pages: ["As armaduras da torre andam sozinhas! Meu tio disse que lâmina quase não faz nada nelas, mas raio sim."]),
    ])

    static let mountainWoman = Person(name: "Dona Alzira", look: .woman, lines: [
        .init(pages: ["Provocar os inimigos, proteger o grupo, curar na hora certa: contra gente grande, não basta bater."]),
    ])

    static let miner = Person(name: "Mineiro João", look: .miner, lines: [
        .init(pages: ["Nas masmorras há alavancas que abrem grades no mesmo andar. Puxem todas."]),
    ])
}
