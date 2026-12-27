import SuiteCore

/// Tudo o que está à vista na mesa, em um vetor só, para o computador copiar depressa.
///
/// As cores vão de 0 a 4. O saco e o cesto de sobras só têm contagens: a ordem do sorteio não existe antes dele.
public struct FuxicoTable: Codable, Equatable, Sendable {
    public static let colors = 5
    /// Fuxicos de cada cor.
    static let each = 20
    /// A partida acaba aqui mesmo que ninguém complete a fileira.
    public static let lastRound = 15
    /// Quanto custa cada lugar do chão, na ordem em que enche.
    public static let floorCosts = [1, 1, 1, 2, 2, 3, 4]
    /// O que vale no chão o dedal, a marca de quem abre a próxima rodada.
    public static let thimble = 5
    public static let rowBonus = 3, columnBonus = 6, colorBonus = 9

    public let players: Int
    /// Fileiras completas que uma pessoa precisa ter para a partida acabar.
    let goal: Int
    private(set) var values: [Int16]

    /// O fuxico desta cor sempre vai nesta coluna da fileira.
    public static func column(_ color: Int, row: Int) -> Int { (color + 2 * row) % colors }
    public static func color(row: Int, column: Int) -> Int { (column - 2 * row + 2 * colors) % colors }

    // MARK: Onde fica cada coisa

    public var basketCount: Int { 2 * players + 1 }
    /// O centro da mesa conta como mais um cesto, o último.
    public var center: Int { basketCount }
    private var marks: Int { (basketCount + 1) * 5 }
    private var bag: Int { marks + 5 }
    private var scraps: Int { bag + 5 }
    private var seats: Int { scraps + 5 }
    /// Linhas (cor e quantidade), colcha, chão e pontos.
    private static let seatSize = 5 + 5 + 25 + 7 + 1

    init(players: Int, goal: Int) {
        self.players = players
        self.goal = goal
        let baskets = (2 * players + 2) * 5
        values = Array(repeating: 0, count: baskets + 15 + players * Self.seatSize)
        for color in 0..<5 { values[bag + color] = Int16(Self.each) }
        for seat in 0..<players {
            for row in 0..<5 { values[line(seat, row)] = -1 }
            for slot in 0..<7 { values[floor(seat, slot)] = -1 }
        }
    }

    @inline(__always) private func seat(_ seat: Int) -> Int { seats + seat * Self.seatSize }
    @inline(__always) private func line(_ seat: Int, _ row: Int) -> Int { self.seat(seat) + row }
    @inline(__always) private func amount(_ seat: Int, _ row: Int) -> Int { self.seat(seat) + 5 + row }
    @inline(__always) private func quilt(_ seat: Int, _ row: Int, _ column: Int) -> Int { self.seat(seat) + 10 + row * 5 + column }
    @inline(__always) private func floor(_ seat: Int, _ slot: Int) -> Int { self.seat(seat) + 35 + slot }
    @inline(__always) private func points(_ seat: Int) -> Int { self.seat(seat) + 42 }

    /// A mesma mesa, contada a partir de outro lugar.
    func turned(to viewer: Int) -> FuxicoTable {
        var next = self
        for other in 0..<players {
            let from = seat((other + viewer) % players), to = seat(other)
            next.values.replaceSubrange(to..<to + Self.seatSize, with: values[from..<from + Self.seatSize])
        }
        next.turn = (turn - viewer + players) % players
        next.starter = (starter - viewer + players) % players
        return next
    }

    // MARK: Leitura

    public private(set) var turn: Int {
        get { Int(values[marks]) }
        set { values[marks] = Int16(newValue) }
    }
    /// Quem abre a rodada seguinte: quem tem o dedal, ou quem abriu esta enquanto ninguém o pegou.
    private(set) var starter: Int {
        get { Int(values[marks + 1]) }
        set { values[marks + 1] = Int16(newValue) }
    }
    public private(set) var round: Int {
        get { Int(values[marks + 2]) }
        set { values[marks + 2] = Int16(newValue) }
    }
    public private(set) var isOver: Bool {
        get { values[marks + 3] == 1 }
        set { values[marks + 3] = newValue ? 1 : 0 }
    }
    /// O dedal ainda está no centro da mesa.
    public private(set) var hasThimble: Bool {
        get { values[marks + 4] == 1 }
        set { values[marks + 4] = newValue ? 1 : 0 }
    }

    /// Quantos fuxicos desta cor há no cesto (ou no centro).
    public func count(_ basket: Int, _ color: Int) -> Int { Int(values[basket * 5 + color]) }
    public func bagCount(_ color: Int) -> Int { Int(values[bag + color]) }
    public func scrapCount(_ color: Int) -> Int { Int(values[scraps + color]) }
    /// A cor em espera na linha; a linha `row` tem `row + 1` lugares.
    public func lineColor(_ seat: Int, _ row: Int) -> Int? {
        let color = Int(values[line(seat, row)])
        return color < 0 ? nil : color
    }
    public func lineCount(_ seat: Int, _ row: Int) -> Int { Int(values[amount(seat, row)]) }
    public func isSewn(_ seat: Int, _ row: Int, _ column: Int) -> Bool { values[quilt(seat, row, column)] == 1 }
    /// Os fuxicos no chão, na ordem; `thimble` é o dedal.
    public func floorItems(_ seat: Int) -> [Int] { (0..<7).map { Int(values[floor(seat, $0)]) }.filter { $0 >= 0 } }
    public func score(_ seat: Int) -> Int { Int(values[points(seat)]) }

    func floorCount(_ seat: Int) -> Int {
        var count = 0
        while count < 7, values[floor(seat, count)] >= 0 { count += 1 }
        return count
    }

    var isRoundOver: Bool {
        for index in 0..<(basketCount + 1) * 5 where values[index] > 0 { return false }
        return true
    }

    // MARK: Jogada

    /// `row` de 0 a 4 é uma linha; 5 é o chão.
    func canTake(_ basket: Int, _ color: Int, to row: Int) -> Bool {
        guard !isOver, (0...basketCount).contains(basket), (0..<5).contains(color), (0...5).contains(row),
              count(basket, color) > 0 else { return false }
        return row == 5 || accepts(turn, color, row)
    }

    @inline(__always) func accepts(_ seat: Int, _ color: Int, _ row: Int) -> Bool {
        let waiting = Int(values[line(seat, row)])
        if waiting < 0 { return !isSewn(seat, row, Self.column(color, row: row)) }
        return waiting == color && lineCount(seat, row) <= row
    }

    /// Pega todos os fuxicos da cor, sem conferir se pode, e passa a vez. Não fecha a rodada.
    mutating func take(_ basket: Int, _ color: Int, to row: Int) {
        let seat = turn
        var amount = count(basket, color)
        values[basket * 5 + color] = 0
        if basket != center {
            for other in 0..<5 {
                values[center * 5 + other] += values[basket * 5 + other]
                values[basket * 5 + other] = 0
            }
        } else if hasThimble {
            hasThimble = false
            starter = seat
            drop(Self.thimble, seat)
        }
        if row < 5 {
            values[line(seat, row)] = Int16(color)
            let fits = min(amount, row + 1 - lineCount(seat, row))
            values[self.amount(seat, row)] += Int16(fits)
            amount -= fits
        }
        for _ in 0..<amount { drop(color, seat) }
        turn = (seat + 1) % players
    }

    private mutating func drop(_ item: Int, _ seat: Int) {
        let slot = floorCount(seat)
        if slot < 7 {
            values[floor(seat, slot)] = Int16(item)
        } else if item != Self.thimble {
            values[scraps + item] += 1
        }
    }

    // MARK: Fim da rodada

    /// Quanto vale costurar neste lugar: a sequência da fileira mais a da coluna que passam por ele.
    public func worth(_ seat: Int, _ row: Int, _ column: Int) -> Int {
        var across = 1, down = 1
        var c = column - 1
        while c >= 0, isSewn(seat, row, c) { across += 1; c -= 1 }
        c = column + 1
        while c < 5, isSewn(seat, row, c) { across += 1; c += 1 }
        var r = row - 1
        while r >= 0, isSewn(seat, r, column) { down += 1; r -= 1 }
        r = row + 1
        while r < 5, isSewn(seat, r, column) { down += 1; r += 1 }
        return (across > 1 ? across : 0) + (down > 1 ? down : 0) + (across == 1 && down == 1 ? 1 : 0)
    }

    func fullRows(_ seat: Int) -> Int { (0..<5).count { row in (0..<5).allSatisfy { isSewn(seat, row, $0) } } }
    func fullColumns(_ seat: Int) -> Int { (0..<5).count { column in (0..<5).allSatisfy { isSewn(seat, $0, column) } } }
    func fullColors(_ seat: Int) -> Int {
        (0..<5).count { color in (0..<5).allSatisfy { isSewn(seat, $0, Self.column(color, row: $0)) } }
    }

    /// Costura as linhas cheias, de cima para baixo, e cobra o chão. Devolve o que cada um ganhou e perdeu.
    @discardableResult mutating func sew() -> [FuxicoSewing] {
        var report: [FuxicoSewing] = []
        for seat in 0..<players {
            var item = FuxicoSewing()
            for row in 0..<5 where lineCount(seat, row) == row + 1 {
                let color = Int(values[line(seat, row)]), column = Self.column(color, row: row)
                let worth = worth(seat, row, column)
                values[quilt(seat, row, column)] = 1
                values[points(seat)] += Int16(worth)
                // Um fuxico vai para a colcha; o resto da linha sobra.
                values[scraps + color] += Int16(row)
                values[line(seat, row)] = -1
                values[amount(seat, row)] = 0
                item.sewn.append(.init(place: GridPoint(row, column), points: worth))
            }
            for slot in 0..<7 {
                let index = floor(seat, slot)
                guard values[index] >= 0 else { break }
                item.floor += Self.floorCosts[slot]
                if values[index] < 5 { values[scraps + Int(values[index])] += 1 }
                values[index] = -1
            }
            values[points(seat)] = max(0, values[points(seat)] - Int16(item.floor))
            report.append(item)
        }
        if round >= Self.lastRound || (0..<players).contains(where: { fullRows($0) >= goal }) { end() }
        return report
    }

    /// Acaba a partida e soma os bônus.
    private mutating func end() {
        isOver = true
        for seat in 0..<players {
            values[points(seat)] += Int16(
                fullRows(seat) * Self.rowBonus + fullColumns(seat) * Self.columnBonus + fullColors(seat) * Self.colorBonus)
        }
    }

    /// Enche os cestos para a rodada seguinte. Se o saco acaba, as sobras voltam para ele.
    mutating func deal(_ draw: (Int) -> Int) {
        round += 1
        turn = starter
        hasThimble = true
        for basket in 0..<basketCount {
            for _ in 0..<4 {
                var total = 0
                for color in 0..<5 { total += Int(values[bag + color]) }
                if total == 0 {
                    for color in 0..<5 {
                        values[bag + color] = values[scraps + color]
                        total += Int(values[bag + color])
                        values[scraps + color] = 0
                    }
                    // Tudo está nas linhas e nas colchas: a rodada começa com menos cestos, ou nem começa.
                    if total == 0 {
                        if isRoundOver { end() }
                        return
                    }
                }
                var pick = draw(total)
                for color in 0..<5 {
                    pick -= Int(values[bag + color])
                    if pick < 0 {
                        values[bag + color] -= 1
                        values[basket * 5 + color] += 1
                        break
                    }
                }
            }
        }
    }

    /// Monta uma colcha, para testes.
    mutating func sewForTest(_ seat: Int, _ places: [(row: Int, column: Int)]) {
        for place in places { values[quilt(seat, place.row, place.column)] = 1 }
    }

    mutating func setStarter(_ seat: Int) { starter = seat }

    /// Todos os fuxicos, onde quer que estejam. É sempre o mesmo número.
    var total: Int {
        var sum = 0
        for index in 0..<(basketCount + 1) * 5 { sum += Int(values[index]) }
        for color in 0..<5 { sum += bagCount(color) + scrapCount(color) }
        for seat in 0..<players {
            for row in 0..<5 {
                sum += lineCount(seat, row)
                for column in 0..<5 where isSewn(seat, row, column) { sum += 1 }
            }
            sum += floorItems(seat).count { $0 != Self.thimble }
        }
        return sum
    }
}

/// O que um lugar costurou e perdeu ao fim de uma rodada.
public struct FuxicoSewing: Codable, Equatable, Sendable {
    public struct Stitch: Codable, Equatable, Sendable {
        public let place: GridPoint
        public let points: Int
    }

    public internal(set) var sewn: [Stitch] = []
    /// Pontos perdidos no chão, antes do limite de zero.
    public internal(set) var floor = 0
}
