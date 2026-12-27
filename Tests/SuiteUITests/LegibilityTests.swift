import AppKit
import Foundation
@testable import SuiteUI
import SwiftUI
import Testing

/// Texto que se lê: contraste das cores comuns e, no código das telas, letras que nunca ficam pequenas ou apagadas demais.
/// Fora da fila principal: ler todos os arquivos nela atrasaria os testes que esperam uma tela.
@Suite struct LegibilityTests {
    @MainActor private static func channels(_ color: Color, dark: Bool) -> [Double] {
        var result: [Double] = []
        NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
            let color = NSColor(color).usingColorSpace(.sRGB)!
            result = [color.redComponent, color.greenComponent, color.blueComponent].map(Double.init)
        }
        return result
    }

    private static func contrast(_ a: [Double], _ b: [Double]) -> Double {
        func light(_ color: [Double]) -> Double {
            zip(color, [0.2126, 0.7152, 0.0722]).reduce(0) { sum, item in
                sum + item.1 * (item.0 <= 0.04045 ? item.0 / 12.92 : pow((item.0 + 0.055) / 1.055, 2.4))
            }
        }
        let (x, y) = (light(a), light(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    @Test(arguments: [false, true]) @MainActor func themeColorsCanBeRead(dark: Bool) {
        let inks = [("ink", Theme.ink), ("faintInk", Theme.faintInk), ("selection", Theme.selection), ("error", Theme.error), ("done", Theme.done)]
        for (name, ink) in inks {
            for (place, paper) in [("cell", Theme.cell), ("backdrop", Theme.backdrop)] {
                let value = Self.contrast(Self.channels(ink, dark: dark), Self.channels(paper, dark: dark))
                #expect(value >= 4.5, "\(name) sobre \(place), \(dark ? "escuro" : "claro"): \(value)")
            }
        }
        for (name, ink) in [("quietInk", Theme.quietInk), ("errorInk", Theme.errorInk), ("doneInk", Theme.doneInk)] {
            for (place, paper) in [("cell", Theme.cell), ("backdrop", Theme.backdrop), ("felt", Theme.felt)] {
                let value = Self.contrast(Self.channels(ink, dark: dark), Self.channels(paper, dark: dark))
                #expect(value >= 4.5, "\(name) sobre \(place), \(dark ? "escuro" : "claro"): \(value)")
            }
        }
        // O que está indisponível também se lê.
        let paper = Self.channels(Theme.cell, dark: dark)
        for ink in [Theme.ink, Theme.quietInk] {
            let faded = zip(Self.channels(ink, dark: dark), paper).map { $0 * Availability.opacity + $1 * (1 - Availability.opacity) }
            #expect(Self.contrast(faded, paper) >= 4.5)
        }
    }

    /// Linhas de código das telas que fazem letras menores que 10 pontos ou apagam botões à mão.
    static func problems(in source: String) -> [String] {
        var found: [String] = []
        let lines = source.components(separatedBy: "\n")
        for (index, line) in lines.enumerated() {
            func flag(_ why: String) { found.append("linha \(index + 1), \(why): \(line.trimmingCharacters(in: .whitespaces))") }
            let isIcon = line.contains("Image(") || line.contains(".icon")
            if !isIcon, line.contains("font(") || line.contains("text("),
               let size = line.firstMatch(of: /size: (?:[a-z]+\([^,()]*, )?(?:max\()?([0-9]+(?:\.[0-9]+)?)[,)]/), Double(size.1)! < 10,
               // O tamanho do ícone costuma vir na linha de baixo.
               index == 0 || !lines[index - 1].contains("Image(") { flag("letra menor que 10") }
            if line.contains("foregroundStyle("), line.contains(/\.secondary\b/) { flag("cinza do sistema, em vez de Theme.quietInk") }
            if line.contains("minimumScaleFactor") { for scale in line.matches(of: /minimumScaleFactor\((0?\.[0-9]+)\)/) where Double(scale.1)! < 0.75 { flag("letra que encolhe demais") } }
            if line.contains(".opacity("), let fade = line.firstMatch(of: /\.opacity\([^?]*\? *(?:1 *: *)?(0?\.[0-9]+)/), Double(fade.1)! < 0.7, !line.contains("isPreparing"),
               lines[max(0, index - 3)...min(lines.count - 1, index + 3)].contains(where: { $0.contains(".disabled(") }) {
                flag("botão apagado à mão, em vez de .drawn ou .available")
            }
            if line.contains(/buttonStyle\(\.(glass|glassProminent|bordered|borderedProminent)\)/) {
                // O resto do mesmo botão: as linhas seguidas que começam com ponto, antes e depois desta.
                func continues(_ line: String) -> Bool { line.trimmingCharacters(in: .whitespaces).hasPrefix(".") }
                var chain = [line] + lines[(index + 1)...].prefix(while: continues)
                if continues(line) { chain += lines[..<index].reversed().prefix(while: continues) }
                if chain.contains(where: { $0.contains(".disabled(") }) {
                    flag("botão que o sistema apaga, em vez de .action, .mainAction ou .borderedAction")
                }
            }
        }
        return found
    }

    @Test func screensKeepTextLegible() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        var folders = [root.appending(path: "Sources")]
        for game in try FileManager.default.contentsOfDirectory(at: root.appending(path: "Games"), includingPropertiesForKeys: nil) {
            folders.append(game.appending(path: "UI"))
        }
        var count = 0
        for folder in folders {
            for case let file as URL in FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) ?? .init() where file.pathExtension == "swift" {
                count += 1
                let bad = Self.problems(in: try String(contentsOf: file, encoding: .utf8))
                #expect(bad.isEmpty, "\(file.pathComponents.suffix(3).joined(separator: "/"))\n\(bad.joined(separator: "\n"))")
            }
        }
        #expect(count > 100)
    }

    /// Na biblioteca, a frase de cada jogo cabe inteira em duas linhas do menor cartão.
    @Test func taglinesFitTheLibrary() throws {
        let games = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "Games")
        var count = 0
        for case let file as URL in FileManager.default.enumerator(at: games, includingPropertiesForKeys: nil) ?? .init()
        where file.lastPathComponent.hasSuffix("Module.swift") {
            guard let found = try String(contentsOf: file, encoding: .utf8).firstMatch(of: /tagline:\s*"([^"]+)"/) else { continue }
            count += 1
            // O cartão mais estreito tem 220 pontos, com 14 de margem de cada lado.
            let box = NSAttributedString(string: String(found.1), attributes: [.font: NSFont.preferredFont(forTextStyle: .callout)])
                .boundingRect(with: NSSize(width: 192, height: 999), options: .usesLineFragmentOrigin)
            #expect(box.height < 34, "\(found.1) não cabe em duas linhas")
        }
        #expect(count > 50)
    }

    @Test func theCheckItselfSees() {
        #expect(Self.problems(in: "Text(a).font(.system(size: 9.5))").count == 1)
        #expect(Self.problems(in: "Text(a).font(.system(size: max(8, cell * 0.2)))").count == 1)
        #expect(Self.problems(in: "Text(a).minimumScaleFactor(0.7)").count == 1)
        #expect(Self.problems(in: "Text(a).foregroundStyle(.secondary)").count == 1)
        #expect(Self.problems(in: ".buttonStyle(.glass)\n.disabled(!ready)").count == 1)
        #expect(Self.problems(in: ".disabled(!ready)\nButton(a) {}.buttonStyle(.glass)").isEmpty)
        #expect(Self.problems(in: ".buttonStyle(.action)\n.disabled(!ready)").isEmpty)
        #expect(Self.problems(in: ".disabled(!ready)\n.opacity(ready ? 1 : 0.45)").count == 1)
        #expect(Self.problems(in: "Image(systemName: a).font(.system(size: 8))\nText(a).font(.system(size: 10))").isEmpty)
    }

    @Test func longNamesShortenWithoutLosingWhatTellsThemApart() {
        #expect(PersonName.forms(of: "Maria Fernanda Sá") == ["Maria Fernanda Sá", "Maria S.", "Maria"])
        #expect(PersonName.forms(of: "Ana Beatriz 2") == ["Ana Beatriz 2", "Ana 2"])
        #expect(PersonName.forms(of: "Ana 2") == ["Ana 2"])
        #expect(PersonName.forms(of: "Lu Sá") == ["Lu Sá", "Lu"])
        #expect(PersonName.forms(of: "Você") == ["Você"])
        #expect(PersonName.forms(of: "") == [""])
    }
}
