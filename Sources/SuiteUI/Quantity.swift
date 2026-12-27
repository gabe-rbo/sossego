/// Um número com o nome no singular ou no plural: "1 ponto", "0 pontos", "12 pontos".
public func quantity(_ count: Int, _ one: String, _ many: String) -> String {
    "\(count) \(abs(count) == 1 ? one : many)"
}
