import SwiftUI

/// Escolha rápida de um conjunto de regras. Mudar qualquer regra depois mostra "Personalizado".
///
/// Para jogos com muitas formas de jogar: `Options` tem um campo por regra, e as variantes conhecidas
/// (como buraco aberto, fechado e STBL) são valores prontos de `Options`.
public struct PresetPicker<Options: Hashable>: View {
    private let title: String
    @Binding private var options: Options
    private let presets: [(name: String, options: Options)]
    private let applying: (Options, Options) -> Options

    /// - Parameter applying: junta a variante escolhida (segundo valor) às opções atuais (primeiro).
    ///   Preserve aqui o que não é regra, como o nível do computador e o número de jogadores.
    public init(
        _ title: String = "Variante",
        selection options: Binding<Options>,
        presets: [(name: String, options: Options)],
        applying: @escaping (Options, Options) -> Options = { _, preset in preset }
    ) {
        self.title = title
        _options = options
        self.presets = presets
        self.applying = applying
    }

    /// A variante cujo conjunto de regras é igual ao atual.
    var current: Int? { presets.firstIndex { applying(options, $0.options) == options } }

    public var body: some View {
        Picker(title, selection: Binding { current } set: { index in
            if let index { options = applying(options, presets[index].options) }
        }) {
            ForEach(presets.indices, id: \.self) { Text(presets[$0].name).tag(Int?.some($0)) }
            if current == nil { Text("Personalizado").tag(Int?.none) }
        }
    }
}
