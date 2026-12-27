import SuiteCore

/// Um quadrado latino sorteado, linha por linha.
///
/// Parte de um quadrado simples, embaralha linhas, colunas e números e depois faz trocas entre pares de linhas:
/// dois números que formam um ciclo em duas linhas trocam de lugar sem estragar as colunas.
public func randomLatinSquare(side: Int, _ random: inout SeededGenerator) -> [Int] {
    let rows = random.shuffled(0..<side), columns = random.shuffled(0..<side), digits = random.shuffled(1...side)
    var square = rows.map { row in columns.map { digits[(row + $0) % side] } }
    guard side > 3 else { return square.flatMap(\.self) }
    for round in 0..<side * side * 4 {
        let a = random.int(below: side)
        let b = (a + 1 + random.int(below: side - 1)) % side
        // Segue o ciclo de colunas em que as duas linhas têm os mesmos números.
        let start = random.int(below: side)
        var cycle = [start]
        while square[b][cycle.last!] != square[a][start] {
            cycle.append(square[a].firstIndex(of: square[b][cycle.last!])!)
        }
        for column in cycle { (square[a][column], square[b][column]) = (square[b][column], square[a][column]) }
        // Alternar com a transposta mistura também as colunas.
        if round % 3 == 0 { square = (0..<side).map { c in (0..<side).map { square[$0][c] } } }
    }
    return square.flatMap(\.self)
}
