import CardCore
import CoreGraphics

/// Em uma sala, as cartas fechadas da mesa são outras a cada jogada: o Mac de quem olha não sabe quais são de verdade.
/// Se cada desenho seguisse a carta, os versos trocariam de lugar sozinhos e a carta que o adversário joga sairia do
/// lugar errado. Aqui cada desenho ganha um número, e o que se segue de uma posição a outra é o lugar.
struct CardIdentities {
    private struct Seen {
        var placement: CardPlacement
        var id: Int
    }

    private var last: [Seen] = []
    private var next = 0

    /// Os números de `placements`, na mesma ordem.
    mutating func ids(for placements: [CardPlacement]) -> [Int] {
        if placements == last.map(\.placement) { return last.map(\.id) }
        var ids = [Int?](repeating: nil, count: placements.count)
        var isFree = [Bool](repeating: true, count: last.count)

        func take(_ index: Int, for new: Int) {
            ids[new] = last[index].id
            isFree[index] = false
        }

        // Uma carta que já estava aberta é ela mesma, aberta ou fechada.
        var known: [Card: Int] = [:]
        for (index, seen) in last.enumerated() where seen.placement.isFaceUp { known[seen.placement.card] = index }
        for (new, placement) in placements.enumerated() {
            if let index = known[placement.card], isFree[index] { take(index, for: new) }
        }
        // Um verso que não saiu do lugar é o mesmo verso. Em uma pilha, vale a ordem.
        var still: [CGPoint: [Int]] = [:]
        for index in last.indices.reversed() where isFree[index] && !last[index].placement.isFaceUp {
            still[last[index].placement.origin, default: []].append(index)
        }
        for (new, placement) in placements.enumerated() where ids[new] == nil && !placement.isFaceUp {
            if let index = still[placement.origin]?.popLast() { take(index, for: new) }
        }
        // A carta que se abriu, ou que andou fechada, veio do verso mais perto que sumiu. O de cima da pilha vai antes.
        for (new, placement) in placements.enumerated() where ids[new] == nil {
            func distance(_ index: Int) -> CGFloat {
                let origin = last[index].placement.origin
                return hypot(origin.x - placement.origin.x, origin.y - placement.origin.y)
            }
            let free = last.indices.reversed().filter { isFree[$0] && !last[$0].placement.isFaceUp }
            if let index = free.min(by: { distance($0) < distance($1) }) { take(index, for: new) }
        }
        let all = ids.map { id in
            if let id { return id }
            next += 1
            return next
        }
        last = zip(placements, all).map(Seen.init)
        return all
    }
}
