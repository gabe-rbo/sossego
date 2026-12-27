import Foundation

// Uso: CatalogTool <saída> <Jogo>...
let arguments = CommandLine.arguments.dropFirst()
guard let output = arguments.first else { fatalError("Informe o arquivo de saída.") }
let games = arguments.dropFirst()

let source = """
    // Gerado pelo CatalogPlugin. Não edite.
    import SuiteUI
    \(games.map { "import \($0)UI" }.joined(separator: "\n"))

    extension GameCatalog {
        /// Nomes das pastas em `Games/` que entraram nesta compilação.
        public nonisolated static let folders: [String] = [\(games.map { "\"\($0)\"" }.joined(separator: ", "))]

        static let generated: [AnyGameModule] = [
    \(games.map { "        AnyGameModule(\($0)Module.self)," }.joined(separator: "\n"))
        ]
    }

    """
try source.write(toFile: output, atomically: true, encoding: .utf8)
