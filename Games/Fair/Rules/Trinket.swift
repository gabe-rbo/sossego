/// As prendas: tudo o que muda a conta, as regras das mãos ou o dinheiro.
public enum Trinket: String, CaseIterable, Codable, Sendable {
    // Por naipe.
    case loveNote, ringToss, greasyPole, fishing, fourCorners, bunting
    // Por valor.
    case greenCorn, hominy, peanutCandy, candyApple, cornQueen, accordionist, wedding, luckySeven
    // Contar de novo.
    case opener, encore, echo, lastLap
    // Cartas que ficam na mão.
    case bestMan, savedPlate, checkedCloth, bridesmaid
    // Pela mão jogada.
    case cottonCandy, pastryStall, hotAirBalloon, countryDuo, forroTrio, squareDance, barnRaising, fullHouseParty
    case loneCard, lastCall, earlyBird, highStakes, debut, longShot
    // Dinheiro que vira pontos.
    case piggyBank, coinPurse, strongbox
    // Contagens.
    case emptyStall, stickerAlbum, potatoSack, broom, seamstress
    // Que crescem.
    case bonfire, bingo, yeast, raffle, fireworks, stubborn
    // Que mudam as regras.
    case shortcut, bonfireJump, cord, dusk, kinfolk, accordion, secondWind, swap
    // Que imitam.
    case parrot, mirrorStall
    // De dinheiro.
    case savingsBook, tip, houseprize, haggle

    public enum Rarity: Int, Sendable {
        case common, uncommon, rare

        public var name: String { ["comum", "incomum", "rara"][rawValue] }
    }

    private var sheet: (String, Rarity, Int, String) {
        switch self {
        case .loveNote: ("Correio elegante", .common, 4, "Cada carta de copas que pontua: +3 de mult.")
        case .ringToss: ("Jogo da argola", .common, 4, "Cada carta de espadas que pontua: +25 pontos.")
        case .greasyPole: ("Pau de sebo", .common, 5, "Cada carta de paus que pontua: +12 pontos e +2 de mult.")
        case .fishing: ("Pescaria", .uncommon, 6, "Cada carta de ouros que pontua: R$ 1.")
        case .fourCorners: ("Quatro cantos", .uncommon, 6, "Se pontuarem os quatro naipes: ×3.")
        case .bunting: ("Bandeirinhas", .uncommon, 6, "Três ou mais pontuando, todas da mesma cor: ×1,5.")
        case .greenCorn: ("Milho verde", .common, 4, "Cada 2, 4, 6, 8 ou 10 que pontua: +4 de mult.")
        case .hominy: ("Canjica", .common, 4, "Cada ás, 3, 5, 7 ou 9 que pontua: +30 pontos.")
        case .peanutCandy: ("Pé de moleque", .common, 5, "Cada 2 a 5 que pontua: +20 pontos e +4 de mult.")
        case .candyApple: ("Maçã do amor", .common, 5, "Cada ás que pontua: +20 pontos e +5 de mult.")
        case .cornQueen: ("Rainha do milho", .rare, 8, "Cada dama que pontua: ×1,5.")
        case .accordionist: ("Sanfoneiro", .common, 4, "Cada valete, dama ou rei que pontua: +30 pontos.")
        case .wedding: ("Casamento na roça", .uncommon, 6, "Se pontuarem um rei e uma dama: ×3.")
        case .luckySeven: ("Sete da sorte", .common, 5, "Cada 7 que pontua: +7 de mult.")
        case .opener: ("Abre-alas", .uncommon, 6, "A primeira carta que pontua conta mais duas vezes.")
        case .encore: ("Bis", .uncommon, 6, "Cada valete, dama ou rei conta mais uma vez.")
        case .echo: ("Eco no galpão", .uncommon, 6, "Cada 2 a 5 conta mais uma vez.")
        case .lastLap: ("Última volta", .uncommon, 7, "A última carta que pontua: ×2.")
        case .bestMan: ("Padrinho", .rare, 8, "Cada rei que fica na mão: ×1,5.")
        case .savedPlate: ("Prato guardado", .common, 5, "Soma ao mult o dobro da menor carta que fica na mão.")
        case .checkedCloth: ("Toalha xadrez", .common, 4, "Cada carta vermelha que fica na mão: +20 pontos.")
        case .bridesmaid: ("Madrinha", .common, 5, "Cada dama que fica na mão: +6 de mult.")
        case .cottonCandy: ("Algodão-doce", .common, 4, "+60 pontos.")
        case .pastryStall: ("Barraca de pastel", .common, 4, "+8 de mult.")
        case .hotAirBalloon: ("Balão", .common, 5, "Jogando até três cartas: +18 de mult.")
        case .countryDuo: ("Dupla caipira", .common, 4, "Se a mão tem um par: +8 de mult.")
        case .forroTrio: ("Trio de forró", .common, 5, "Se a mão tem uma trinca: +100 pontos.")
        case .squareDance: ("Quadrilha", .rare, 8, "Se a mão tem sequência: ×3.")
        case .barnRaising: ("Mutirão", .uncommon, 6, "Se a mão tem naipe: +60 pontos e +10 de mult.")
        case .fullHouseParty: ("Arraial lotado", .common, 5, "Jogando cinco cartas: +40 pontos e +6 de mult.")
        case .loneCard: ("Carta solitária", .uncommon, 6, "Jogando uma carta só: ×4.")
        case .lastCall: ("Saideira", .uncommon, 6, "Na última mão da rodada: ×3.")
        case .earlyBird: ("Chegou cedo", .common, 5, "Na primeira mão da rodada: +20 de mult.")
        case .highStakes: ("Tudo ou nada", .common, 4, "Sem descartes sobrando: +15 de mult.")
        case .debut: ("Estreia", .common, 5, "Tipo de mão ainda não jogado na rodada: +10 de mult.")
        case .longShot: ("Azarão", .uncommon, 5, "Se a mão for só carta alta: ×3.")
        case .piggyBank: ("Cofrinho", .uncommon, 6, "+1 de mult a cada R$ 3 guardados.")
        case .coinPurse: ("Porta-níquel", .common, 4, "+4 pontos por real guardado.")
        case .strongbox: ("Baú do festeiro", .rare, 8, "Com R$ 20 ou mais: ×2.")
        case .emptyStall: ("Barraca vazia", .uncommon, 7, "×1, mais 0,5 por vaga de prenda livre.")
        case .stickerAlbum: ("Álbum de figurinhas", .common, 5, "+4 de mult por prenda que você tem.")
        case .potatoSack: ("Saco de batatas", .common, 4, "+2 pontos por carta que resta no monte.")
        case .broom: ("Vassoura", .rare, 9, "×1, mais 0,25 por carta que falta para as 52 do baralho.")
        case .seamstress: ("Costureira", .uncommon, 6, "+5 de mult por carta enfeitada no baralho.")
        case .bonfire: ("Fogueira", .uncommon, 6, "Ganha +2 de mult a cada mão com par, já contando esta.")
        case .bingo: ("Bingo", .common, 5, "Ganha +20 pontos a cada mão de cinco cartas, já contando esta.")
        case .yeast: ("Fermento", .uncommon, 6, "Ganha +3 de mult a cada rodada vencida.")
        case .raffle: ("Rifa", .common, 5, "Ganha +4 pontos a cada carta descartada.")
        case .fireworks: ("Foguetório", .rare, 9, "×1, e ganha +0,5 a cada leilão vencido.")
        case .stubborn: ("Teimoso", .uncommon, 6, "+4 de mult por mão seguida do mesmo tipo, depois da primeira.")
        case .shortcut: ("Atalho", .uncommon, 7, "Sequência e naipe valem com quatro cartas.")
        case .bonfireJump: ("Pula-fogueira", .uncommon, 6, "A sequência pode pular um número a cada passo.")
        case .cord: ("Cordão", .uncommon, 6, "Todas as cartas jogadas pontuam.")
        case .dusk: ("Lusco-fusco", .uncommon, 6, "Para o naipe, copas vale ouros e espadas vale paus.")
        case .kinfolk: ("Parentada", .uncommon, 6, "Valetes, damas e reis formam par entre si.")
        case .accordion: ("Fole aberto", .uncommon, 6, "Você segura duas cartas a mais.")
        case .secondWind: ("Fôlego", .uncommon, 6, "Uma mão a mais por rodada.")
        case .swap: ("Troca-troca", .common, 5, "Dois descartes a mais por rodada.")
        case .parrot: ("Papagaio", .rare, 10, "Imita a conta da prenda à direita.")
        case .mirrorStall: ("Sala de espelhos", .rare, 10, "Imita a conta da primeira prenda.")
        case .savingsBook: ("Caderneta", .common, 5, "Os juros vão até R$ 10.")
        case .tip: ("Gorjeta", .common, 4, "R$ 1 por descarte que sobrar na rodada vencida.")
        case .houseprize: ("Prêmio da casa", .common, 5, "R$ 4 a mais por rodada vencida.")
        case .haggle: ("Pechincha", .common, 4, "Tudo na barraca custa R$ 1 a menos.")
        }
    }

    public var name: String { sheet.0 }
    public var rarity: Rarity { sheet.1 }
    public var price: Int { sheet.2 }
    public var text: String { sheet.3 }
    public var sellPrice: Int { max(1, price / 2) }
}
