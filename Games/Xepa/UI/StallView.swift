import SuiteUI
import SwiftUI
import XepaRules

/// A barraca: quem vai, para onde, e as melhorias compradas com os trocados. Cobre toda a área do jogo.
struct StallView: View {
    @Binding var progress: StallProgress
    @Binding var options: XepaOptions
    /// Minuto da partida em espera, se há uma.
    let ongoing: String?
    let best: (XepaOptions) -> Int
    let onContinue: () -> Void
    let onPlay: () -> Void

    @State private var width: CGFloat = 520

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Barraca").font(.title.bold())
                        Text("Os trocados de cada partida compram melhorias que ficam.").foregroundStyle(Theme.quietInk)
                    }
                    Spacer()
                    Coins(amount: progress.coins).font(.title2.weight(.semibold))
                }
                heroes
                let layout = width >= 760 ? AnyLayout(HStackLayout(alignment: .top, spacing: 14)) : AnyLayout(VStackLayout(spacing: 14))
                layout {
                    trip
                    talents
                }
            }
            .padding(16)
            .frame(maxWidth: 980)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) { playBar }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { width = $0 })
        .background(Theme.backdrop)
    }

    private var playBar: some View {
        HStack(spacing: 12) {
            let play = Button(action: onPlay) {
                Label("Abrir a feira com \(options.hero.name)", systemImage: "play.fill").frame(minWidth: 200)
            }
            // Com uma partida em espera, o Return continua essa, para não perdê-la sem querer.
            if let ongoing {
                play.buttonStyle(.glass)
                Button("Continuar (\(ongoing))", systemImage: "arrow.uturn.forward", action: onContinue)
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
            } else {
                play.buttonStyle(.glassProminent).keyboardShortcut(.defaultAction)
            }
        }
        .controlSize(.extraLarge)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    // MARK: Feirantes

    private var heroes: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: width >= 620 ? 4 : 2), spacing: 10) {
            ForEach(HeroKind.allCases, id: \.self) { hero in heroCard(hero) }
        }
    }

    private func heroCard(_ hero: HeroKind) -> some View {
        let isHired = progress.heroes.contains(hero), isChosen = options.hero == hero
        return Button {
            if isHired || progress.hire(hero) { options.hero = hero }
        } label: {
            VStack(spacing: 4) {
                HStack(spacing: 0) {
                    SpriteIcon(.hero(hero)).equatable().frame(width: 60, height: 60).opacity(isHired ? 1 : 0.45)
                    SpriteIcon(.arm(hero.arm)).equatable().frame(width: 32, height: 32).opacity(isHired ? 1 : 0.45)
                }
                Text(hero.name).font(.headline)
                Text(hero.note).font(.caption).foregroundStyle(Theme.quietInk).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if !isHired { HStack(spacing: 4) { Text("Chamar por"); Coins(amount: hero.price) }.font(.caption.weight(.semibold)) }
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 142)
            .background(Theme.cell, in: .rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(isChosen ? Theme.selection : Theme.line, lineWidth: isChosen ? 3 : 1) }
            .contentShape(.rect)
        }
        .buttonStyle(.drawn)
        .disabled(!isHired && progress.coins < hero.price)
        .accessibilityLabel("\(hero.name). \(hero.note)")
        .accessibilityValue(isHired ? "" : "Custa \(hero.price) trocados")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    // MARK: Lugar

    private var trip: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Onde").font(.headline).accessibilityAddTraits(.isHeader)
            Picker("Onde", selection: $options.venue) {
                ForEach(progress.venues, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            note(options.venue.note)
            if let next = Venue.allCases.first(where: { !progress.venues.contains($0) }) {
                Label("Aguente \(StallProgress.minutesToUnlock) minutos \(progress.venues.last == .square ? "na Praça" : "no Beco") para abrir o \(next.name).", systemImage: "lock.fill")
                    .font(.callout).foregroundStyle(Theme.quietInk)
            }
            Text("Dificuldade").font(.headline).accessibilityAddTraits(.isHeader)
            Picker("Dificuldade", selection: $options.difficulty) {
                ForEach(Difficulty.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            note(options.difficulty.note)
            Text("Duração").font(.headline).accessibilityAddTraits(.isHeader)
            Picker("Duração", selection: $options.mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            note(options.mode.note)
            let rate = options.difficulty.pay * options.venue.pay
            note("Trocados: \(rate.formatted(.number.locale(.init(identifier: "pt_BR")).precision(.fractionLength(0...2))))×. Recorde: \(best(options).formatted(.number.locale(.init(identifier: "pt_BR")))) pontos.")
        }
        .modifier(Panel())
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(Theme.quietInk).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Melhorias

    private var talents: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Melhorias").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Devolver tudo", systemImage: "arrow.counterclockwise") { progress.refundTalents() }
                    .buttonStyle(.action)
                    .controlSize(.small)
                    .disabled(progress.talents.allSatisfy { $0 == 0 })
                    .help("Devolve todos os trocados gastos em melhorias")
            }
            ForEach(Talent.allCases, id: \.self) { talent in row(talent) }
        }
        .modifier(Panel())
    }

    private func row(_ talent: Talent) -> some View {
        let level = progress.level(of: talent)
        return HStack(spacing: 9) {
            Image(systemName: talent.symbol).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(talent.name).font(.callout.weight(.semibold))
                    HStack(spacing: 2) {
                        ForEach(0..<talent.topLevel, id: \.self) { Image(systemName: $0 < level ? "circle.fill" : "circle").font(.system(size: 7)) }
                    }
                }
                Text(talent.note).font(.caption).foregroundStyle(Theme.quietInk)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(talent.name), nível \(level) de \(talent.topLevel). \(talent.note)")
            Spacer(minLength: 4)
            if let price = progress.price(of: talent) {
                Button { progress.buy(talent) } label: { Coins(amount: price).frame(minWidth: 50) }
                    .buttonStyle(.action)
                    .disabled(progress.coins < price)
                    .accessibilityLabel("Comprar \(talent.name) por \(tally(price)) trocados")
            } else {
                Text("Completa").font(.caption).foregroundStyle(Theme.quietInk)
            }
        }
    }
}

private struct Coins: View {
    let amount: Int

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "circle.circle.fill")
            Text(amount.formatted(.number.locale(.init(identifier: "pt_BR")))).monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(amount) trocados")
    }
}

/// Cartão opaco dos painéis.
private struct Panel: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.cell, in: .rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
    }
}
