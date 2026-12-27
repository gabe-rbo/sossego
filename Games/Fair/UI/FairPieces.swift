import CardCore
import CardUI
import FairRules
import SuiteUI
import SwiftUI

extension Trinket {
    var symbol: String {
        switch self {
        case .staircase: "stairs"
        case .downhill: "arrow.down.right"
        case .checkedCloth: "checkerboard.rectangle"
        case .neighbours: "house.and.flag.fill"
        case .twins: "person.2.fill"
        case .caller: "megaphone.fill"
        case .farewell: "hand.wave.fill"
        case .filling: "circle.circle.fill"
        case .vanguard: "flag.fill"
        case .tailLight: "lightbulb.fill"
        case .loveNote: "envelope.fill"
        case .ringToss: "target"
        case .greasyPole: "figure.climbing"
        case .fishing: "fish.fill"
        case .peanutBrittle: "takeoutbag.and.cup.and.straw.fill"
        case .cornQueen: "crown.fill"
        case .candyApple: "apple.logo"
        case .luckySeven: "7.circle.fill"
        case .twentyOne: "21.circle.fill"
        case .roundSum: "10.circle.fill"
        case .lightWeight: "leaf.fill"
        case .fullPlate: "fork.knife"
        case .primeNumber: "number"
        case .evenSum: "equal.circle.fill"
        case .oddSum: "plusminus.circle.fill"
        case .shortHop: "figure.jumprope"
        case .bothEnds: "arrow.left.and.right"
        case .bookends: "heart.circle.fill"
        case .squareDance: "figure.dance"
        case .twoStep: "shoeprints.fill"
        case .uniform: "tshirt.fill"
        case .huddle: "person.3.fill"
        case .redString: "link"
        case .nightParty: "moon.stars.fill"
        case .savedPlate: "takeoutbag.and.cup.and.straw"
        case .cheerleaders: "hands.clap.fill"
        case .upTheSleeve: "hand.raised.fill"
        case .backRow: "chair.fill"
        case .crescendo: "chart.line.uptrend.xyaxis"
        case .repertoire: "music.note.list"
        case .halfway: "flag.checkered"
        case .comeback: "arrow.uturn.up"
        case .countedCoins: "centsign.circle.fill"
        case .kitty: "bag.fill"
        case .bigSpender: "wallet.bifold.fill"
        case .tip: "hand.thumbsup.fill"
        case .haggle: "tag.fill"
        case .houseGift: "gift.fill"
        case .embers: "flame.fill"
        case .bingoCard: "circle.grid.3x3.fill"
        case .houseRecord: "trophy.fill"
        case .maypole: "arrow.up.to.line"
        case .vow: "hands.and.sparkles.fill"
        case .album: "book.fill"
        case .carousel: "arrow.triangle.2.circlepath"
        case .almostEqual: "equal.square.fill"
        case .wildSeven: "wand.and.stars"
        case .halfColour: "circle.lefthalf.filled"
        case .accordion: "music.note"
        case .cleanSwap: "sparkles"
        case .extraToken: "ticket.fill"
        case .sackRace: "figure.run"
        case .middleStall: "tent.fill"
        case .gate: "door.left.hand.open"
        case .backOfSquare: "building.columns.fill"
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
        case .embers: "+\(2 * counter) de mult"
        case .bingoCard: "+\(5 * counter.nonzeroBitCount) pontos"
        case .houseRecord: "+\(3 * counter) de mult"
        case .maypole: "×\((1 + 0.3 * Double(counter)).formatted())"
        case .vow: "+\(6 * counter) de mult"
        default: nil
        }
    }
}

extension Enhancement {
    var symbol: String {
        switch self {
        case .ribbon: "gift.fill"
        case .glitter: "sparkles"
        case .mirror: "arrow.left.and.right.righttriangle.left.righttriangle.right.fill"
        case .coin: "dollarsign.circle.fill"
        case .chameleon: "paintpalette.fill"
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
    var isNarrow = false

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: kind.symbol)
                .font(.title2)
                .foregroundStyle(kind.tint)
                .frame(height: 26)
            Text(kind.name)
                .font((isNarrow ? Font.caption2 : .caption).weight(.medium))
                .multilineTextAlignment(.center)
                .lineLimit(isNarrow ? 3 : 2, reservesSpace: true)
                .minimumScaleFactor(0.75)
            Text(counter > 0 ? kind.grown(counter) ?? " " : " ")
                .font(.caption2)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: isNarrow ? .infinity : 100)
        .padding(isNarrow ? 2 : 6)
        .padding(.vertical, isNarrow ? 4 : 0)
        .background(isActive ? Theme.glow : Theme.cell, in: .rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(kind.tint.opacity(0.5), lineWidth: 1.5) }
    }
}
