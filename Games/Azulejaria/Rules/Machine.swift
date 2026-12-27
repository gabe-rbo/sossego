/// O que ocupa uma casa da oficina. Tudo tem uma casa só; o que muda são os lados por onde entra e sai.
public enum Machine: UInt8, Codable, CaseIterable, Sendable {
    case empty
    case belt
    /// Boca de entrada e boca de saída do túnel.
    case tunnelIn, tunnelOut
    /// Recebe por trás e reparte entre a frente e os dois lados.
    case splitter
    /// Só sobre uma jazida. Tira barro moldado ou pigmento.
    case pottery
    /// Recebe por trás. A metade oeste sai pela esquerda, a leste pela direita.
    case saw
    /// Gira um quarto de volta para a direita.
    case lathe
    /// Base pela esquerda, o que vai por cima pela direita, sai pela frente.
    case press
    /// Azulejo por trás, pigmento por qualquer dos lados, sai pela frente.
    case glazer
    /// Dois pigmentos pelos lados, a mistura sai pela frente.
    case mixer
    /// Engole o que chegar, por qualquer lado.
    case rubble
    /// Casa do depósito, no centro do mapa. Não se constrói nem se apaga.
    case depot

    /// Passos por peça, sem melhorias. Zero é imediato.
    var duration: Int {
        switch self {
        case .pottery: 60
        case .saw: 40
        case .lathe: 30
        case .press: 60
        case .glazer: 50
        case .mixer: 50
        default: 0
        }
    }

    /// Transporta em vez de transformar.
    public var isConveyor: Bool { self == .belt || self == .tunnelIn || self == .tunnelOut }

    /// Lados por onde sai, relativos à frente, na volta do relógio.
    var exits: [Int] {
        switch self {
        case .belt, .tunnelOut, .pottery, .lathe, .press, .glazer, .mixer: [0]
        case .splitter: [0, 1, 3]
        case .saw: [3, 1]
        case .empty, .tunnelIn, .rubble, .depot: []
        }
    }

    /// Lados por onde entra, relativos à frente.
    var entrances: [Int] {
        switch self {
        case .belt: [2, 1, 3]
        case .tunnelIn, .splitter, .saw, .lathe: [2]
        case .press, .mixer: [3, 1]
        case .glazer: [2, 1, 3]
        case .rubble, .depot: [0, 1, 2, 3]
        case .empty, .tunnelOut, .pottery: []
        }
    }
}

/// A planta: 60 × 38 casas, com o depósito no centro. Lados: 0 leste, 1 sul, 2 oeste, 3 norte.
public enum Plan {
    public static let width = 60
    public static let height = 38
    public static let count = width * height
    /// Casas entre as duas bocas de um túnel, no máximo.
    public static let tunnelReach = 5
    public static let depotX = 28..<32
    public static let depotY = 17..<21

    public static func cell(_ x: Int, _ y: Int) -> Int? {
        x >= 0 && x < width && y >= 0 && y < height ? y * width + x : nil
    }

    public static func position(_ cell: Int) -> (x: Int, y: Int) { (cell % width, cell / width) }

    public static func neighbor(_ cell: Int, _ side: Int) -> Int? {
        let (x, y) = position(cell)
        switch side & 3 {
        case 0: return x + 1 < width ? cell + 1 : nil
        case 1: return y + 1 < height ? cell + width : nil
        case 2: return x > 0 ? cell - 1 : nil
        default: return y > 0 ? cell - width : nil
        }
    }

    public static func isDepot(_ cell: Int) -> Bool {
        let (x, y) = position(cell)
        return depotX.contains(x) && depotY.contains(y)
    }
}

/// O que há embaixo de uma casa.
public enum Deposit: Equatable, Sendable {
    case clay(motif: Int)
    case pigment(glaze: Int)

    /// 0 é nada, 1 a 4 barro, 5 a 7 os pigmentos azul, amarelo e vermelho.
    public init?(code: UInt8) {
        switch code {
        case 1...4: self = .clay(motif: Int(code))
        case 5...7: self = .pigment(glaze: 1 << (Int(code) - 5))
        default: return nil
        }
    }

    public var product: Tile {
        switch self {
        case .clay(let motif): .raw(motif)
        case .pigment(let glaze): .pot(glaze)
        }
    }
}
