/// Pesos de `GoPolicy` em `Float16`. Foram treinados do zero para este projeto, em partidas da busca contra ela mesma.
enum GoWeights {
    static let base64 = """
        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
        AACjKF8v
        """
}
