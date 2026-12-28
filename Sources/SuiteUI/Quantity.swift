/// "2.235" ou "−60": com ponto de milhar e o sinal de menos de verdade, não um hífen.
public func tally(_ number: Int) -> String { (number < 0 ? "−" : "") + number.magnitude.formatted(.number.locale(.init(identifier: "pt_BR"))) }

/// Um número com o nome no singular ou no plural: "1 ponto", "0 pontos", "1.200 pontos".
public func quantity(_ count: Int, _ one: String, _ many: String) -> String {
    "\(tally(count)) \(abs(count) == 1 ? one : many)"
}
