import CardCore
import CardUI
import FairRules
import SuiteUI
import SwiftUI

extension Trinket {
    var symbol: String {
        switch self {
        case .loveNote: "envelope.fill"
        case .ringToss: "target"
        case .greasyPole: "figure.climbing"
        case .fishing: "fish.fill"
        case .fourCorners: "square.grid.2x2.fill"
        case .bunting: "flag.2.crossed.fill"
        case .greenCorn: "leaf.fill"
        case .hominy: "cup.and.saucer.fill"
        case .peanutCandy: "takeoutbag.and.cup.and.straw.fill"
        case .candyApple: "apple.logo"
        case .cornQueen: "crown.fill"
        case .accordionist: "music.note"
        case .wedding: "heart.circle.fill"
        case .luckySeven: "7.circle.fill"
        case .opener: "megaphone.fill"
        case .encore: "repeat"
        case .echo: "wave.3.right"
        case .lastLap: "flag.checkered"
        case .bestMan: "person.fill"
        case .savedPlate: "fork.knife"
        case .checkedCloth: "checkerboard.rectangle"
        case .bridesmaid: "person.2.fill"
        case .cottonCandy: "cloud.fill"
        case .pastryStall: "frying.pan.fill"
        case .hotAirBalloon: "balloon.fill"
        case .countryDuo: "person.line.dotted.person.fill"
        case .forroTrio: "music.note.list"
        case .squareDance: "figure.dance"
        case .barnRaising: "hammer.fill"
        case .fullHouseParty: "party.popper.fill"
        case .loneCard: "1.circle.fill"
        case .lastCall: "moon.stars.fill"
        case .earlyBird: "sunrise.fill"
        case .highStakes: "flame.fill"
        case .debut: "star.fill"
        case .longShot: "hare.fill"
        case .piggyBank: "banknote.fill"
        case .coinPurse: "bag.fill"
        case .strongbox: "shippingbox.fill"
        case .emptyStall: "tent.fill"
        case .stickerAlbum: "book.fill"
        case .potatoSack: "figure.run"
        case .broom: "paintbrush.fill"
        case .seamstress: "scissors"
        case .bonfire: "flame.circle.fill"
        case .bingo: "circle.grid.3x3.fill"
        case .yeast: "bubbles.and.sparkles.fill"
        case .raffle: "ticket.fill"
        case .fireworks: "fireworks"
        case .stubborn: "lock.fill"
        case .shortcut: "arrow.turn.up.right"
        case .bonfireJump: "figure.jumprope"
        case .cord: "link"
        case .dusk: "sun.horizon.fill"
        case .kinfolk: "person.3.fill"
        case .accordion: "arrow.left.and.right"
        case .secondWind: "wind"
        case .swap: "arrow.triangle.2.circlepath"
        case .parrot: "bird.fill"
        case .mirrorStall: "square.on.square"
        case .savingsBook: "text.book.closed.fill"
        case .tip: "hand.thumbsup.fill"
        case .houseprize: "gift.fill"
        case .haggle: "tag.fill"
        }
    }

    var tint: Color {
        switch rarity {
        case .common: Theme.selection
        case .uncommon: Theme.done
        case .rare: Theme.error
        }
    }

    /// O que ela já juntou, para as que crescem.
    func grown(_ counter: Int) -> String? {
        switch self {
        case .bonfire: "+\(2 * counter) de mult"
        case .bingo: "+\(20 * counter) pontos"
        case .yeast: "+\(3 * counter) de mult"
        case .raffle: "+\(4 * counter) pontos"
        case .fireworks: "×\((1 + 0.5 * Double(counter)).formatted())"
        default: nil
        }
    }
}

extension Enhancement {
    var symbol: String {
        switch self {
        case .ribbon: "gift.fill"
        case .glitter: "sparkles"
        case .mirror: "circle.lefthalf.filled"
        case .coin: "dollarsign.circle.fill"
        case .rainbow: "rainbow"
        case .stamp: "seal.fill"
        }
    }
}

/// Uma carta do baralho com o enfeite, se tiver.
struct FairCardView: View, Equatable {
    let card: FairCard
    let width: CGFloat
    var isDimmed = false

    var body: some View {
        CardView(card.card, isFaceUp: true, metrics: CardMetrics(width: width))
            .overlay(alignment: .bottomLeading) {
                if let enhancement = card.enhancement {
                    Image(systemName: enhancement.symbol)
                        .font(.system(size: width * 0.2, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: width * 0.34, height: width * 0.34)
                        .background(Color(light: 0x7A4FB0, dark: 0x8E63C4), in: .circle)
                        .padding(width * 0.06)
                }
            }
            .opacity(isDimmed ? 0.45 : 1)
            .help([card.card.name, card.enhancement.map { "\($0.name): \($0.text)" }].compactMap(\.self)
                .joined(separator: "\n"))
            .accessibilityElement()
            .accessibilityLabel(card.card.name + (card.enhancement.map { ", " + $0.name } ?? ""))
    }
}

/// Uma prenda, como um bilhete.
struct TrinketTile: View {
    let kind: Trinket
    var counter = 0
    var isActive = false

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: kind.symbol)
                .font(.title2)
                .foregroundStyle(kind.tint)
                .frame(height: 26)
            Text(kind.name)
                .font(.caption.weight(.medium))
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
                .minimumScaleFactor(0.8)
            Text(counter > 0 ? kind.grown(counter) ?? " " : " ")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: 100)
        .padding(6)
        .background(isActive ? Theme.glow : Theme.cell, in: .rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(kind.tint.opacity(0.5), lineWidth: 1.5) }
    }
}
