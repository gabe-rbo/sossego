/// Posição ou deslocamento no campo, em casas. O eixo `y` cresce para baixo.
public typealias Place = SIMD2<Double>

extension SIMD2<Double> {
    public var length: Double { (x * x + y * y).squareRoot() }

    public func distance(to other: Self) -> Double { (self - other).length }

    /// O mesmo rumo com comprimento 1, ou zero se não há rumo.
    public var direction: Self {
        let size = length
        return size > 0 ? self / size : .zero
    }

    /// O ponto a uma fração do caminho até `other`.
    public func mixed(with other: Self, _ fraction: Double) -> Self { self + (other - self) * fraction }

    /// Anda no máximo `step` até `other`, sem passar dele.
    public func moved(toward other: Self, by step: Double) -> Self {
        let gap = distance(to: other)
        return gap <= step ? other : self + (other - self) * (step / gap)
    }
}
