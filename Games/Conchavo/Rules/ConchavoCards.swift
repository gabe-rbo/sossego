/// Os cinco papéis. Cada um tem um poder diferente, e quem diz ter um papel pode estar mentindo.
public enum Role: Int, CaseIterable, Codable, Hashable, Sendable {
    case treasurer, reporter, lawyer, trickster, seer
}

public enum Action: Int, CaseIterable, Codable, Hashable, Sendable {
    /// Recebe 1 moeda. Ninguém pode impedir.
    case work
    /// Recebe 2 moedas, a não ser que um malandro fique com uma delas.
    case potluck
    /// Paga caro e derruba um aliado de alguém. Ninguém pode impedir.
    case scandal
    /// Tesoureiro: 2 moedas da mesa e 1 de alguém.
    case tax
    /// Jornalista: paga e derruba um aliado de alguém, que pode ter um advogado.
    case denounce
    /// Malandro: toma até 2 moedas de alguém, que pode ter uma cartomante.
    case swindle
    /// Cartomante: recebe 1 moeda, vê uma carta do monte e pode trocá-la por uma sua.
    case fortune

    /// O papel que é preciso dizer que se tem.
    public var claim: Role? {
        switch self {
        case .work, .potluck, .scandal: nil
        case .tax: .treasurer
        case .denounce: .reporter
        case .swindle: .trickster
        case .fortune: .seer
        }
    }

    /// O papel que impede a ação.
    public var blocker: Role? {
        switch self {
        case .potluck: .trickster
        case .denounce: .lawyer
        case .swindle: .seer
        default: nil
        }
    }

    public var needsTarget: Bool {
        switch self {
        case .scandal, .tax, .denounce, .swindle: true
        case .work, .potluck, .fortune: false
        }
    }
}

/// Até dois aliados escondidos, sem vetor, para as simulações copiarem depressa.
public struct Hand: Codable, Equatable, Sendable {
    /// Um aliado que quem olha não pode ver.
    static let unknown: Int8 = 7
    private static let none: Int8 = -1

    private var first = none
    private var second = none

    init(_ cards: [Int8] = []) { cards.forEach { add($0) } }

    public var count: Int { first == Self.none ? 0 : second == Self.none ? 1 : 2 }

    subscript(index: Int) -> Int8 {
        get { index == 0 ? first : second }
        set { if index == 0 { first = newValue } else { second = newValue } }
    }

    /// Os papéis, ou `nil` no lugar dos que não se podem ver.
    public var roles: [Role?] { (0..<count).map { Role(rawValue: Int(self[$0])) } }

    func has(_ role: Role) -> Bool { first == Int8(role.rawValue) || second == Int8(role.rawValue) }
    func index(of role: Role) -> Int? {
        first == Int8(role.rawValue) ? 0 : second == Int8(role.rawValue) ? 1 : nil
    }

    mutating func add(_ card: Int8) { if first == Self.none { first = card } else { second = card } }

    mutating func remove(at index: Int) -> Int8 {
        let card = self[index]
        if index == 0 { first = second }
        second = Self.none
        return card
    }
}
