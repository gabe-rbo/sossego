import Foundation
import SuiteCore

/// Antes da versão 0.2.0, o Veredas chegou a gravar a partida e as opções com o número 2, embora o formato servisse. O
/// número voltou a 1, para os arquivos da versão 0.1.0 continuarem valendo, e aqui os que levaram o 2 passam a valer também.
public enum VeredasSaves {
    private struct Header: Decodable { var rulesVersion: Int }

    /// Troca só o número. O resto do arquivo fica igual, byte por byte.
    public static func renumber(in store: SaveStore, game: String) {
        for store in [store, store.preferences] {
            guard let data = store.read(game), (try? JSONDecoder().decode(Header.self, from: data))?.rulesVersion == 2
            else { continue }
            let text = String(decoding: data, as: UTF8.self), number = "\"rulesVersion\":2"
            guard text.ranges(of: number).count == 1 else { continue }
            try? store.write(Data(text.replacing(number, with: "\"rulesVersion\":1").utf8), for: game)
        }
    }
}
