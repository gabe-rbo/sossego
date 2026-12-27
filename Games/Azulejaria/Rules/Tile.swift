/// Um azulejo, ou um pote de pigmento, em 64 bits.
///
/// O azulejo tem até duas camadas de quatro quartos. Cada quarto ocupa 6 bits: 3 do relevo (0 é vazio) e
/// 3 do esmalte. Os quartos seguem a volta do relógio: nordeste, sudeste, sudoeste, noroeste.
public struct Tile: Hashable, Sendable {
    public let bits: UInt64

    public init(bits: UInt64) { self.bits = bits }

    public static let none = Tile(bits: 0)
    private static let potFlag: UInt64 = 1 << 63
    private static let layerMask: UInt64 = 0xFFFFFF

    public var isNone: Bool { bits == 0 }

    // MARK: Pigmento

    /// Um pote. Os esmaltes são somas de três bits: azul 1, amarelo 2, vermelho 4.
    public static func pot(_ glaze: Int) -> Tile { Tile(bits: potFlag | UInt64(glaze)) }
    public var isPot: Bool { bits & Self.potFlag != 0 }
    public var potGlaze: Int { Int(bits & 7) }

    // MARK: Quartos

    public struct Quarter: Hashable, Sendable {
        /// De 1 a 4.
        public let motif: Int
        /// De 0 (barro cru) a 7.
        public let glaze: Int

        public init(motif: Int, glaze: Int) {
            self.motif = motif
            self.glaze = glaze
        }
    }

    public static let motifs = 1...4

    /// Um azulejo inteiro, cru, de um só relevo.
    public static func raw(_ motif: Int) -> Tile {
        Tile(bits: (0..<4).reduce(0) { $0 | UInt64(motif) << UInt64($1 * 6) })
    }

    public func quarter(_ index: Int, layer: Int = 0) -> Quarter? {
        let value = Int(bits >> UInt64(layer * 24 + index * 6)) & 63
        return value & 7 == 0 ? nil : Quarter(motif: value & 7, glaze: value >> 3)
    }

    public init(layers: [[Quarter?]]) {
        var bits: UInt64 = 0
        for (layer, quarters) in layers.prefix(2).enumerated() {
            for (index, quarter) in quarters.prefix(4).enumerated() {
                guard let quarter else { continue }
                bits |= UInt64(quarter.motif | quarter.glaze << 3) << UInt64(layer * 24 + index * 6)
            }
        }
        self.bits = bits
    }

    private func layer(_ index: Int) -> UInt64 { bits >> UInt64(index * 24) & Self.layerMask }
    public var layerCount: Int { isPot || isNone ? 0 : layer(1) != 0 ? 2 : 1 }

    /// Quantos quartos de barro há aqui.
    public var quarterCount: Int {
        guard !isPot else { return 0 }
        return (0..<8).count { bits >> UInt64($0 * 6) & 7 != 0 }
    }

    /// Quais dos quatro quartos de uma camada estão ocupados.
    private static func shape(_ layer: UInt64) -> Int {
        (0..<4).reduce(0) { layer >> UInt64($1 * 6) & 7 == 0 ? $0 : $0 | 1 << $1 }
    }

    /// Uma camada sem nada embaixo desce.
    private static func settled(_ low: UInt64, _ high: UInt64) -> Tile {
        Tile(bits: low == 0 ? high : low | high << 24)
    }

    // MARK: Máquinas

    /// Metades oeste e leste.
    public var halves: (west: Tile, east: Tile) {
        let east: UInt64 = 0xFFF, west: UInt64 = 0xFFF000
        return (Self.settled(layer(0) & west, layer(1) & west), Self.settled(layer(0) & east, layer(1) & east))
    }

    /// Um quarto de volta para a direita.
    public var turned: Tile {
        func turn(_ layer: UInt64) -> UInt64 { (layer << 6 | layer >> 18) & Self.layerMask }
        return Tile(bits: turn(layer(0)) | turn(layer(1)) << 24)
    }

    /// Encaixa `other`: lado a lado, se os quartos não se cruzam, ou um nível acima. `nil` se passar de duas camadas.
    public func joined(with other: Tile) -> Tile? {
        let a = (layer(0), layer(1)), b = (other.layer(0), other.layer(1))
        if Self.shape(a.0) & Self.shape(b.0) == 0, Self.shape(a.1) & Self.shape(b.1) == 0 {
            return Tile(bits: a.0 | b.0 | (a.1 | b.1) << 24)
        }
        guard b.1 == 0, Self.shape(a.1) & Self.shape(b.0) == 0 else { return nil }
        return Tile(bits: a.0 | (a.1 | b.0) << 24)
    }

    /// Esmalta a camada de cima inteira.
    public func glazed(_ glaze: Int) -> Tile {
        let top = layerCount - 1
        guard top >= 0 else { return self }
        var painted: UInt64 = 0
        for index in 0..<4 {
            let motif = layer(top) >> UInt64(index * 6) & 7
            if motif != 0 { painted |= (motif | UInt64(glaze) << 3) << UInt64(index * 6) }
        }
        let shift = UInt64(top * 24)
        return Tile(bits: bits & ~(Self.layerMask << shift) | painted << shift)
    }

    // MARK: Valor

    /// Moedas que o depósito paga: mais por esmalte difícil, por mistura de quartos e por relevo duplo.
    public var value: Int {
        guard layerCount > 0 else { return 0 }
        var work = 0, kinds: Set<Quarter> = []
        for layer in 0..<layerCount {
            for quarter in (0..<4).compactMap({ quarter($0, layer: layer) }) {
                work += 1 + 2 * quarter.glaze.nonzeroBitCount
                kinds.insert(quarter)
            }
        }
        return max(1, work / 4) + 2 * (kinds.count - 1) + (layerCount == 2 ? 3 : 0)
    }
}

extension Tile: Codable {
    public init(from decoder: Decoder) throws { bits = try decoder.singleValueContainer().decode(UInt64.self) }
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(bits)
    }
}

/// Escrita curta para encomendas e testes: `"P1P1A0--/E2E2E2E2"`. Cada quarto é a letra do relevo e o número do
/// esmalte, ou `--`; a barra separa as camadas. P pétala, A arco, Q quina, E estrela.
extension Tile: ExpressibleByStringLiteral, CustomStringConvertible {
    private static let letters = Array("PAQE")

    public init(stringLiteral text: String) {
        self.init(layers: text.split(separator: "/").map { layer in
            let marks = Array(layer)
            return stride(from: 0, to: marks.count - 1, by: 2).map { at in
                guard let motif = Self.letters.firstIndex(of: marks[at]), let glaze = marks[at + 1].wholeNumberValue else { return nil }
                return Quarter(motif: motif + 1, glaze: glaze)
            }
        })
    }

    public var description: String {
        guard !isPot else { return "pote \(potGlaze)" }
        return (0..<max(1, layerCount)).map { layer in
            (0..<4).map { index in quarter(index, layer: layer).map { "\(Self.letters[$0.motif - 1])\($0.glaze)" } ?? "--" }.joined()
        }.joined(separator: "/")
    }
}
