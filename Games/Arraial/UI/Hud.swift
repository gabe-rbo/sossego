import ArraialRules
import SuiteUI
import SwiftUI

/// O que as barras mostram, já arredondado. Elas só são refeitas quando um destes valores muda, e não a
/// cada quadro.
struct HudValues: Equatable {
    var gold, lives, wave, totalWaves: Int
    /// Segundos até a próxima onda, ou `nil`.
    var countdown: Int?
    var canCallWave: Bool
    var nextWave: Int
    var stage: Int
    var stormWait, militiaWait, skillWait: Int
    var hero: HeroKind
    var heroLevel: Int
    /// Em vinte avos.
    var heroHealth, heroProgress: Int
    var heroReturn: Int
    var isFinished: Bool

    init(_ state: ArraialState) {
        func seconds(_ ticks: Int) -> Int { (ticks + 59) / 60 }
        gold = state.gold
        lives = state.lives
        wave = state.wave
        totalWaves = state.totalWaves
        countdown = state.countdown > 0 ? seconds(state.countdown) : nil
        canCallWave = state.canCallWave
        nextWave = state.wave
        stage = state.options.stage
        stormWait = seconds(state.stormCooldown)
        militiaWait = seconds(state.militiaCooldown)
        skillWait = seconds(state.hero.skillCooldown)
        hero = state.hero.kind
        heroLevel = state.hero.level
        let fighter = state.heroFighter
        heroHealth = Int((fighter.health / fighter.maxHealth * 20).rounded(.up))
        heroProgress = Int(state.hero.progress * 20)
        heroReturn = fighter.isStanding ? 0 : seconds(fighter.recovery)
        isFinished = ArraialRules.status(of: state).isFinished
    }
}

/// Vidas, moedas e onda, com a próxima onda e o botão de chamá-la.
struct TopBar: View, Equatable {
    let values: HudValues
    let callWave: () -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool { a.values == b.values }

    var body: some View {
        HStack(spacing: 14) {
            Label("\(values.lives)", systemImage: "heart.fill")
                .foregroundStyle(values.lives > 5 ? AnyShapeStyle(.primary) : AnyShapeStyle(Theme.error))
                .accessibilityLabel(quantity(values.lives, "vida", "vidas"))
            Label("\(tally(values.gold))", systemImage: "circle.circle.fill")
                .accessibilityLabel(quantity(values.gold, "moeda", "moedas"))
            Label("\(values.wave)/\(values.totalWaves)", systemImage: "flag.fill")
                .accessibilityLabel("Onda \(values.wave) de \(values.totalWaves)")
            Spacer(minLength: 4)
            if values.nextWave < values.totalWaves {
                HStack(spacing: 5) {
                    ForEach(Stage.all[values.stage].roster(ofWave: values.nextWave), id: \.kind) { group in
                        HStack(spacing: 1) {
                            SpriteIcon.enemy(group.kind).equatable().frame(width: 28, height: 28)
                            Text("\(group.count)").font(.caption.weight(.semibold))
                        }
                        .help("\(group.kind.stats.name): \(group.kind.stats.note)")
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(group.count) \(group.kind.stats.name). \(group.kind.stats.note)")
                    }
                }
                Button(action: callWave) {
                    HStack(spacing: 5) {
                        Image(systemName: "forward.fill")
                        if let countdown = values.countdown {
                            Text("\(countdown) s · +\(countdown)")
                        } else {
                            Text(values.wave == 0 ? "Começar" : "Onda")
                        }
                    }
                }
                .buttonStyle(.mainAction)
                .disabled(!values.canCallWave)
                .help("Chamar a próxima onda (N). Cada segundo adiantado vale uma moeda.")
            }
        }
        .font(.headline.monospacedDigit())
        .labelStyle(.titleAndIcon)
        .lineLimit(1)
        .frame(height: 34)
    }
}

/// Herói e poderes.
struct PowerBar: View, Equatable {
    let values: HudValues
    let aim: Aim?
    let prompt: String?
    let choose: (Aim) -> Void
    let useSkill: () -> Void

    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.values == b.values && a.aim == b.aim && a.prompt == b.prompt
    }

    var body: some View {
        HStack(spacing: 10) {
            heroButton
            power(values.hero.skillName, "E", values.hero == .caipora ? "speaker.wave.3.fill" : "arrow.down.to.line",
                  wait: values.skillWait, isActive: false, note: values.hero.skillNote,
                  isReady: values.heroReturn == 0, action: useSkill)
            power("Temporal", "Q", "cloud.bolt.rain.fill", wait: values.stormWait, isActive: aim == .storm,
                  note: "Raios caem na área escolhida. Fica mais forte a cada onda.", isReady: values.wave > 0) { choose(.storm) }
            power("Mutirão", "W", "person.2.fill", wait: values.militiaWait, isActive: aim == .militia,
                  note: "Vizinhos seguram o caminho por 20 segundos.", isReady: true) { choose(.militia) }
            Spacer(minLength: 4)
            if let prompt {
                Text(prompt)
                    .font(.callout)
                    .foregroundStyle(Theme.quietInk)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }
        }
        .frame(height: 52)
    }

    private var heroButton: some View {
        Button { choose(.hero) } label: {
            HStack(spacing: 6) {
                // Fora de combate, a contagem ocupa o lugar do retrato.
                SpriteIcon.hero(values.hero).equatable()
                    .frame(width: 38, height: 38)
                    .opacity(values.heroReturn > 0 ? 0 : 1)
                    .overlay { if values.heroReturn > 0 { Text("\(values.heroReturn)").font(.title3.bold().monospacedDigit()) } }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Nível \(values.heroLevel)").font(.caption.weight(.semibold))
                    bar(values.heroHealth, Theme.done)
                    bar(values.heroProgress, Theme.selection)
                }
                .frame(width: 56)
            }
            .padding(.horizontal, 6)
            .frame(height: 44)
        }
        .buttonStyle(.drawn)
        .glassEffect(aim == .hero ? .regular.tint(Theme.selection.opacity(0.5)).interactive() : .regular.interactive(),
                     in: .rect(cornerRadius: 14))
        .disabled(values.heroReturn > 0)
        .help("Mover o herói (H, ou botão direito no campo)")
        .accessibilityLabel("\(values.hero.name), nível \(values.heroLevel), vida \(values.heroHealth * 5)%. Mover")
    }

    private func bar(_ twentieths: Int, _ color: Color) -> some View {
        Capsule().fill(.quaternary).frame(height: 5).overlay(alignment: .leading) {
            Capsule().fill(color).frame(width: 56 * CGFloat(min(20, max(0, twentieths))) / 20)
        }
    }

    private func power(
        _ name: String, _ key: String, _ symbol: String, wait: Int, isActive: Bool, note: String, isReady: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Group {
                    if wait > 0 { Text("\(wait)").font(.headline.monospacedDigit()) } else { Image(systemName: symbol).font(.body) }
                }
                .frame(height: 18)
                Text(key).font(.caption2.weight(.bold)).foregroundStyle(Theme.quietInk)
            }
            .frame(width: 44, height: 44)
            .contentShape(.circle)
        }
        .buttonStyle(.drawn)
        .glassEffect(isActive ? .regular.tint(Theme.selection.opacity(0.5)).interactive() : .regular.interactive(), in: .circle)
        .disabled(wait > 0 || !isReady)
        .help("\(name) (\(key)): \(note)")
        .accessibilityLabel(wait > 0 ? "\(name), pronto em \(quantity(wait, "segundo", "segundos"))" : name)
        .accessibilityHint(note)
    }
}
