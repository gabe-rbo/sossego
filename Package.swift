// swift-tools-version: 6.2
import Foundation
import PackageDescription

// Sem dependências externas. Compile sempre com `scripts/jogos`, nunca com `swift build` direto:
// o SwiftPM guarda este manifesto em cache pelo texto do arquivo e ignoraria pastas novas em Games/.

// MARK: Descoberta dos jogos
//
// Cada pasta `Games/<Nome>/` com `Rules/` e `UI/` vira os alvos `<Nome>Rules`, `<Nome>UI` e,
// se existir `Tests/`, `<Nome>Tests`. Ninguém precisa editar este arquivo para adicionar um jogo.
// `GAMES=Klondike,Chess` restringe a compilação a esses jogos.
// `RULES_ONLY=1` deixa de fora toda a interface: é o ciclo rápido de `scripts/jogos rules <Nome>`.

let gamesRoot = URL(fileURLWithPath: Context.packageDirectory).appendingPathComponent("Games")

func isDirectory(_ url: URL) -> Bool {
    var flag: ObjCBool = false
    return FileManager.default.fileExists(atPath: url.path, isDirectory: &flag) && flag.boolValue
}

let allGames = ((try? FileManager.default.contentsOfDirectory(atPath: gamesRoot.path)) ?? [])
    .filter { name in
        let folder = gamesRoot.appendingPathComponent(name)
        return !name.hasPrefix(".")
            && isDirectory(folder.appendingPathComponent("Rules"))
            && isDirectory(folder.appendingPathComponent("UI"))
    }
    .sorted()

let filter = Context.environment["GAMES"].map { Set($0.split(separator: ",").map(String.init)) }
let games = filter.map { wanted in allGames.filter(wanted.contains) } ?? allGames

// Código de regras dividido por alguns jogos fica em `Kits/<Nome>Kit/` (`Sources/` e `Tests/`). Um jogo
// pede um kit escrevendo o nome dele em `Games/<Jogo>/Kits.txt`, um por linha.

let kitsRoot = URL(fileURLWithPath: Context.packageDirectory).appendingPathComponent("Kits")

func kitNames(usedBy game: String) -> [String] {
    let list = try? String(contentsOf: gamesRoot.appendingPathComponent("\(game)/Kits.txt"), encoding: .utf8)
    return (list ?? "").split(whereSeparator: \.isWhitespace).map(String.init)
}

func kits(usedBy game: String) -> [Target.Dependency] {
    kitNames(usedBy: game).map { .init(stringLiteral: $0) }
}

/// Com `GAMES`, só os kits dos jogos escolhidos, ou um kit citado pelo nome.
let wantedKits = filter.map { $0.union(games.flatMap(kitNames(usedBy:))) }

let kitTargets: [Target] = ((try? FileManager.default.contentsOfDirectory(atPath: kitsRoot.path)) ?? [])
    .filter { isDirectory(kitsRoot.appendingPathComponent("\($0)/Sources")) && wantedKits?.contains($0) != false }
    .sorted()
    .flatMap { name -> [Target] in
        var targets: [Target] = [
            .target(name: name, dependencies: ["SuiteCore", "CardCore"], path: "Kits/\(name)/Sources"),
        ]
        if isDirectory(kitsRoot.appendingPathComponent("\(name)/Tests")) {
            targets.append(.testTarget(
                name: "\(name)Tests",
                dependencies: ["SuiteCore", "CardCore", "SuiteTestSupport", .init(stringLiteral: name)],
                path: "Kits/\(name)/Tests"))
        }
        return targets
    }

let rulesOnly = Context.environment["RULES_ONLY"] == "1"

let gameTargets: [Target] = games.flatMap { name -> [Target] in
    var targets: [Target] = [
        .target(name: "\(name)Rules", dependencies: ["SuiteCore", "CardCore"] + kits(usedBy: name), path: "Games/\(name)/Rules"),
    ]
    if !rulesOnly {
        targets.append(.target(
            name: "\(name)UI",
            dependencies: ["SuiteCore", "CardCore", "SuiteUI", "CardUI", .init(stringLiteral: "\(name)Rules")]
                + kits(usedBy: name),
            path: "Games/\(name)/UI"))
    }
    if isDirectory(gamesRoot.appendingPathComponent("\(name)/Tests")) {
        targets.append(.testTarget(
            name: "\(name)Tests",
            dependencies: ["SuiteCore", "CardCore", "SuiteTestSupport", .init(stringLiteral: "\(name)Rules")]
                + kits(usedBy: name),
            path: "Games/\(name)/Tests"))
    }
    return targets
}

// MARK: Pacote

/// Regras e modelos, sem interface.
let coreTargets: [Target] = [
    .target(name: "SuiteCore"),
    .target(name: "CardCore", dependencies: ["SuiteCore"]),
    .target(name: "SuiteTestSupport", dependencies: ["SuiteCore"]),
    // Salas no mesmo Wi-Fi: código, mensagens e conexão.
    .target(name: "RoomCore"),
]

let interfaceTargets: [Target] = [
    .target(name: "SuiteUI", dependencies: ["SuiteCore", "RoomCore"]),
    .target(name: "CardUI", dependencies: ["SuiteCore", "CardCore", "SuiteUI"]),
    // A lista de jogos é gerada durante a compilação a partir das dependências de GameCatalog.
    .executableTarget(name: "CatalogTool"),
    .plugin(name: "CatalogPlugin", capability: .buildTool(), dependencies: ["CatalogTool"]),
    .target(
        name: "GameCatalog",
        dependencies: ["SuiteUI"] + games.map { .init(stringLiteral: "\($0)UI") },
        plugins: ["CatalogPlugin"]),
    .executableTarget(name: "SuiteApp", dependencies: ["SuiteCore", "SuiteUI", "RoomCore", "GameCatalog"]),
    .testTarget(name: "SuiteCoreTests", dependencies: ["SuiteCore", "SuiteTestSupport"]),
    .testTarget(name: "RoomCoreTests", dependencies: ["RoomCore"]),
    .testTarget(name: "CardCoreTests", dependencies: ["CardCore", "SuiteCore"]),
    .testTarget(name: "CardUITests", dependencies: ["CardUI", "CardCore"]),
    .testTarget(name: "SuiteUITests", dependencies: ["SuiteUI", "SuiteCore", "RoomCore"]),
    .testTarget(name: "GameCatalogTests", dependencies: ["GameCatalog", "SuiteUI"]),
]

let package = Package(
    name: "Sossego",
    defaultLocalization: "pt-BR",
    platforms: [.macOS(.v26)],
    targets: coreTargets + (rulesOnly ? [] : interfaceTargets) + kitTargets + gameTargets
)
