import GameCatalog
import SuiteCore
import SuiteUI
import SwiftUI

@main
struct SossegoApp: App {
    var body: some Scene {
        Window("Sossego", id: "biblioteca") {
            LibraryView(store: .standard)
                .frame(minWidth: 760, minHeight: 560)
                // Os textos são em português; sem isto, "1.000" viraria "1,000" num Mac em inglês.
                .environment(\.locale, Locale(identifier: "pt_BR"))
        }
        .defaultSize(width: 1080, height: 740)
        .commands {
            SidebarCommands()
            CommandGroup(after: .appInfo) {
                Button("Buscar atualizações…", systemImage: "arrow.triangle.2.circlepath") { UpdateCenter.shared.ask() }
            }
            GameMenu()
        }
    }
}

/// Comandos do jogo aberto, com os atalhos de sempre do Mac.
private struct GameMenu: Commands {
    @FocusedValue(\.gameCommands) private var game

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Novo jogo…", systemImage: "plus") { game?.newGame() }
                .keyboardShortcut("n")
                .disabled(game == nil)
            Button("Recomeçar", systemImage: "arrow.counterclockwise") { game?.restart?() }
                .keyboardShortcut("r")
                .disabled(game?.restart == nil)
        }
        CommandGroup(replacing: .undoRedo) {
            Button("Desfazer", systemImage: "arrow.uturn.backward") { game?.undo?() }
                .keyboardShortcut("z")
                .disabled(game?.undo == nil)
            Button("Refazer", systemImage: "arrow.uturn.forward") { game?.redo?() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(game?.redo == nil)
        }
        CommandGroup(replacing: .help) {
            Button("Como jogar", systemImage: "questionmark") { game?.help() }
                .keyboardShortcut("?")
                .disabled(game == nil)
            Button("Tutorial", systemImage: "play") { game?.tutorial?() }
                .disabled(game?.tutorial == nil)
        }
    }
}
