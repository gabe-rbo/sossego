/// Conjuntos disjuntos (union-find): diz se dois pontos já estão ligados, direta ou indiretamente.
///
/// É um valor pequeno, feito para ser copiado durante uma busca. Une pelo tamanho e não encurta caminhos ao
/// consultar, então `root` não muda nada e custa no máximo o logaritmo do número de pontos.
@frozen
public struct DisjointSets: Equatable, Sendable {
    /// O pai de cada ponto. Nas raízes, o tamanho do conjunto com sinal negativo.
    @usableFromInline var links: [Int32]

    @inlinable public init(count: Int) { links = Array(repeating: -1, count: count) }

    /// O representante do conjunto de `item`. Só serve para comparar: muda quando conjuntos se unem.
    @inlinable public func root(of item: Int) -> Int {
        var item = item
        while links[item] >= 0 { item = Int(links[item]) }
        return item
    }

    @inlinable public func areJoined(_ a: Int, _ b: Int) -> Bool { root(of: a) == root(of: b) }

    /// Quantos pontos há no conjunto de `item`.
    @inlinable public func size(of item: Int) -> Int { -Int(links[root(of: item)]) }

    /// Une os dois conjuntos. Devolve `false` se já eram o mesmo.
    @inlinable @discardableResult
    public mutating func join(_ a: Int, _ b: Int) -> Bool {
        var (big, small) = (root(of: a), root(of: b))
        guard big != small else { return false }
        if links[big] > links[small] { swap(&big, &small) }
        links[big] += links[small]
        links[small] = Int32(big)
        return true
    }
}
