import Foundation
import SwiftUI

/// Uma página do tutorial de um jogo: um desenho, um título e duas ou três frases curtas.
public struct TutorialPage: Sendable {
    public let title: String
    /// Texto simples, sem Markdown, que cabe em três linhas.
    public let text: String
    public let drawing: @MainActor @Sendable () -> AnyView

    /// - Parameter drawing: uma `TutorialScene`, ou qualquer view do tamanho dela, feita com a arte do próprio jogo.
    public init<Drawing: View>(_ title: String, _ text: String, drawing: @escaping @MainActor @Sendable () -> Drawing) {
        self.title = title
        self.text = text
        self.drawing = { AnyView(drawing()) }
    }
}

extension EnvironmentValues {
    /// As páginas do jogo aberto. Vazio, não há tutorial. Quem preenche é `AnyGameModule`.
    @Entry public var tutorial: [TutorialPage] = []
}

/// Quando o tutorial aparece sem ninguém pedir: uma vez por jogo, na primeira visita.
enum TutorialMemory {
    private static func key(_ game: String) -> String { "TutorialVisto.\(game)" }

    static func opensAlone(_ game: String, in defaults: UserDefaults = .standard) -> Bool {
        let variables = ProcessInfo.processInfo.environment
        if variables["SOSSEGO_TUTORIAL"] == "1" { return true }
        // Cópias de teste, que abrem direto em um jogo, mostram o jogo.
        if variables["SOSSEGO_JOGO"] != nil || defaults.bool(forKey: "RodarEmSegundoPlano") { return false }
        return !defaults.bool(forKey: key(game))
    }

    static func markSeen(_ game: String, in defaults: UserDefaults = .standard) { defaults.set(true, forKey: key(game)) }
}

/// As páginas de um tutorial, que passam com os botões, as setas, as bolinhas ou um arrasto.
public struct TutorialView: View {
    /// O desenho e o texto têm lugar fixo, para nada pular de uma página para outra.
    public static let textSize = CGSize(width: TutorialScene<EmptyView>.width, height: 68)
    static let fontSize: CGFloat = 14

    private let game: String
    private let pages: [TutorialPage]
    private let close: () -> Void

    @State private var page: Int
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(game: String, pages: [TutorialPage], page: Int = 0, close: @escaping () -> Void) {
        self.game = game
        self.pages = pages
        self.close = close
        _page = State(initialValue: page)
    }

    private var isLast: Bool { page == pages.count - 1 }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Como jogar \(game)").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.quietInk)
                Spacer(minLength: 8)
                Text("\(page + 1) de \(pages.count)").font(.system(size: 12)).foregroundStyle(Theme.quietInk)
            }
            .frame(width: Self.textSize.width)
            .padding(.bottom, 10)
            current
            controls.padding(.top, 14)
        }
        .padding(22)
        .background(Theme.cell)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { isFocused = true }
        .onKeyPress(phases: .down, action: handle)
        .passesPages { step in go(to: page + step) }
    }

    private var current: some View {
        VStack(spacing: 0) {
            pages[page].drawing()
                .frame(width: Self.textSize.width, height: TutorialScene<EmptyView>.height)
                .accessibilityHidden(true)
            Text(pages[page].title)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .frame(width: Self.textSize.width, height: 26)
                .padding(.top, 14)
                .padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            Text(pages[page].text)
                .font(.system(size: Self.fontSize))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .frame(width: Self.textSize.width, height: Self.textSize.height, alignment: .top)
        }
        .id(page)
        .transition(.opacity)
        .gesture(DragGesture(minimumDistance: 30).onEnded { drag in
            let across = drag.translation.width
            guard abs(across) > 50, abs(across) > abs(drag.translation.height) else { return }
            go(to: page + (across < 0 ? 1 : -1))
        })
    }

    private var controls: some View {
        HStack(spacing: 0) {
            Button { page == 0 ? close() : go(to: page - 1) } label: { Text(page == 0 ? "Pular" : "Voltar").frame(width: 76) }
                .buttonStyle(.glass)
            Spacer(minLength: 8)
            dots
            Spacer(minLength: 8)
            Button { isLast ? close() : go(to: page + 1) } label: { Text(isLast ? "Jogar" : "Próximo").frame(width: 76) }
                .buttonStyle(.glassProminent)
        }
        .controlSize(.large)
        .frame(width: Self.textSize.width)
    }

    private var dots: some View {
        HStack(spacing: 2) {
            ForEach(Array(pages.indices), id: \.self) { index in
                Button { go(to: index) } label: {
                    Circle().fill(index == page ? Theme.selection : Theme.line)
                        .frame(width: index == page ? 10 : 8, height: index == page ? 10 : 8)
                        .frame(width: 18, height: 26)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Página \(index + 1), \(pages[index].title)")
                .accessibilityAddTraits(index == page ? .isSelected : [])
            }
        }
    }

    private func go(to next: Int) {
        guard pages.indices.contains(next), next != page else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { page = next }
        AccessibilityNotification.Announcement("\(pages[next].title). \(pages[next].text)").post()
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        switch press.key {
        case .leftArrow: go(to: page - 1)
        case .rightArrow: go(to: page + 1)
        case .return, .space: isLast ? close() : go(to: page + 1)
        case .escape: close()
        default: return .ignored
        }
        return .handled
    }
}
