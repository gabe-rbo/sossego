import LatinKit

/// Os números que cada casa de uma fileira tem em alguma ordem de torres diferentes em que se veem `visible` delas,
/// ou `nil` se não há nenhuma.
///
/// Em vez de listar as ordens, percorre os conjuntos de torres já postas: a mais alta do conjunto diz se a próxima
/// aparece. São no máximo 512 conjuntos, contra 362 880 ordens com nove torres.
func skylineSupport(_ sets: [DigitSet], visible: Int) -> [DigitSet]? {
    let count = sets.count
    let choices = sets.map { Int($0.rawValue >> 1) }
    let full = 1 << count - 1

    /// Bit `v`: dá para pôr as torres do conjunto nas primeiras casas e ver `v` delas.
    var before = Array(repeating: UInt16(0), count: full + 1)
    before[0] = 1
    /// Bit `v`: com `v` torres vistas até aqui, dá para completar a fileira vendo `visible`.
    var after = Array(repeating: UInt16(0), count: full + 1)
    after[full] = 1 << UInt16(visible)

    for built in 0..<full where before[built] != 0 {
        for tower in 0..<count where choices[built.nonzeroBitCount] & ~built & 1 << tower != 0 {
            before[built | 1 << tower] |= built >> tower == 0 ? before[built] << 1 : before[built]
        }
    }
    var support = Array(repeating: DigitSet(), count: count)
    for built in (0..<full).reversed() where before[built] != 0 {
        let cell = built.nonzeroBitCount
        for tower in 0..<count where choices[cell] & ~built & 1 << tower != 0 {
            let rest = after[built | 1 << tower]
            let needed = built >> tower == 0 ? rest >> 1 : rest
            after[built] |= needed
            if before[built] & needed != 0 { support[cell].insert(DigitSet(tower + 1)) }
        }
    }
    return support[0].isEmpty ? nil : support
}
