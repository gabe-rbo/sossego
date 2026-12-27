import Foundation
import PackagePlugin

/// Gera `Catalog.generated.swift` com um item para cada dependência `<Nome>UI` dentro de `Games/`.
@main
struct CatalogPlugin: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        let gamesRoot = context.package.directoryURL.appending(path: "Games").path + "/"
        let names = target.dependencies.compactMap { dependency -> String? in
            guard case .target(let module) = dependency,
                  let source = module as? SourceModuleTarget,
                  source.directoryURL.path.hasPrefix(gamesRoot),
                  source.name.hasSuffix("UI")
            else { return nil }
            return String(source.name.dropLast(2))
        }
        let output = context.pluginWorkDirectoryURL.appending(path: "Catalog.generated.swift")
        return [.buildCommand(
            displayName: "Gerando o catálogo de jogos",
            executable: try context.tool(named: "CatalogTool").url,
            arguments: [output.path] + names.sorted(),
            outputFiles: [output])]
    }
}
