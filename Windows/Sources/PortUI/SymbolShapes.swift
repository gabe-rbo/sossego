import Foundation
import PortDraw

enum SymbolShapes {
    struct Shape {
        var filled: Path?
        var lines: Path?
    }

    static func has(_ name: String) -> Bool { all[name] != nil || pictures[name] != nil }

    /// Um caminho escrito como no SVG, com M, L, H, V, C, Q e Z e coordenadas absolutas. Duas letras são nossas:
    /// `O x y raio` é um círculo e `R x y largura altura raio`, um retângulo de cantos redondos.
    static func path(_ text: String) -> Path {
        var tokens: [(letter: Character, numbers: [CGFloat])] = []
        var word = ""
        func finishWord() {
            if let number = Double(word) { tokens[tokens.count - 1].numbers.append(CGFloat(number)) }
            word = ""
        }
        for character in text {
            if character.isLetter {
                finishWord()
                tokens.append((character, []))
            } else if character == " " {
                finishWord()
            } else {
                word.append(character)
            }
        }
        finishWord()

        return Path { path in
            var place = CGPoint.zero
            for (letter, numbers) in tokens {
                func point(_ index: Int) -> CGPoint { CGPoint(x: numbers[index], y: numbers[index + 1]) }
                switch letter {
                case "M":
                    place = point(0)
                    path.move(to: place)
                case "L":
                    for index in stride(from: 0, to: numbers.count, by: 2) {
                        place = point(index)
                        path.addLine(to: place)
                    }
                case "H":
                    place.x = numbers[0]
                    path.addLine(to: place)
                case "V":
                    place.y = numbers[0]
                    path.addLine(to: place)
                case "C":
                    for index in stride(from: 0, to: numbers.count, by: 6) {
                        place = point(index + 4)
                        path.addCurve(to: place, control1: point(index), control2: point(index + 2))
                    }
                case "Q":
                    place = point(2)
                    path.addQuadCurve(to: place, control: point(0))
                case "Z": path.closeSubpath()
                case "O":
                    let radius = numbers[2]
                    path.addEllipse(in: CGRect(x: numbers[0] - radius, y: numbers[1] - radius, width: 2 * radius, height: 2 * radius))
                case "R":
                    path.addRoundedRect(
                        in: CGRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3]),
                        cornerSize: CGSize(width: numbers[4], height: numbers[4]))
                default: break
                }
            }
        }
    }

    nonisolated(unsafe) static let all: [String: Shape] = {
        var shapes = filled.mapValues { Shape(filled: path($0)) }
        for (name, text) in lines { shapes[name, default: Shape()].lines = path(text) }
        return shapes
    }()

    private static let star = "M12 1.8L15.1 8.6L22.4 9.4L17 14.4L18.5 21.7L12 18L5.5 21.7L7 14.4L1.6 9.4L8.9 8.6Z"
    private static let heart = "M12 21C5 15.5 2 12.3 2 8.3C2 5.2 4.4 3 7.2 3C9.2 3 11 4 12 5.8C13 4 14.8 3 16.8 3C19.6 3 22 5.2 22 8.3C22 12.3 19 15.5 12 21Z"
    private static let shield = "M12 2L20.5 5V11C20.5 16.5 17 20.3 12 22C7 20.3 3.5 16.5 3.5 11V5Z"
    private static let house = "M12 2.5L22 11.2H19.3V21H14.3V14.5H9.7V21H4.7V11.2H2Z"
    private static let bolt = "M13.5 1.5L4.5 13.5H11L9.8 22.5L19.5 10H12.7Z"
    private static let speaker = "M2 9H6L12 4V20L6 15H2Z"
    private static let hexagon = "M12 1.5L21.2 6.8V17.2L12 22.5L2.8 17.2V6.8Z"

    private static let filled: [String: String] = [
        "bell.fill": "M12 2C12.9 2 13.6 2.7 13.6 3.6C16.8 4.4 18.5 7 18.5 10.5V15L21 18.5H3L5.5 15V10.5C5.5 7 7.2 4.4 10.4 3.6C10.4 2.7 11.1 2 12 2ZM9.3 20H14.7C14.4 21.6 13.4 22.5 12 22.5C10.6 22.5 9.6 21.6 9.3 20Z",
        "balloon.fill": "M12 1.5C16.4 1.5 19.5 4.8 19.5 9C19.5 13.4 16 17.2 13.3 18L14.5 20.5H9.5L10.7 18C8 17.2 4.5 13.4 4.5 9C4.5 4.8 7.6 1.5 12 1.5ZM11.4 20.5H12.6V23H11.4Z",
        "books.vertical.fill": "R2 3 5 18 1R8.2 6 4.6 15 1M14 6.5L18.3 5.3L22.5 20L18.2 21.2Z",
        "flashlight.on.fill": "M6.5 9H17.5L15 13.5V22H9V13.5ZM6.5 5.5H17.5V7.8H6.5ZM11.2 1H12.8V4H11.2ZM5 1.2L6.9 3.6L5.7 4.4L3.8 2ZM19 1.2L17.1 3.6L18.3 4.4L20.2 2Z",
        "key.fill": "M7.5 2.5C10.7 2.5 13 4.9 13 8C13 9 12.8 9.8 12.4 10.6L22 20.2V22.5H18V20H15.5V17.5H13L9.4 13.2C8.8 13.4 8.1 13.5 7.5 13.5C4.4 13.5 2 11.1 2 8C2 4.9 4.4 2.5 7.5 2.5ZO6.5 7 1.7",
        "mountain.2.fill": "M8.5 5L13 13L15.8 9L23 20.5H1Z",
        "music.mic": "O16.5 7.5 5.2M11.6 10.2L14 12.6L5 21.5L2.7 19.2Z",
        "pianokeys": "M2 4H22V20H2ZM3.6 5.6V18.4H7.3V13.5H6.2V5.6ZM8.9 5.6V13.5H7.9V18.4H16.1V13.5H15.1V5.6ZM11.4 5.6V13.5H12.6V5.6ZM17.8 5.6V13.5H16.7V18.4H20.4V5.6Z",
        "folder.fill": "M2 5C2 4.2 2.7 3.5 3.5 3.5H9.5L12 6H20.5C21.3 6 22 6.7 22 7.5V19C22 19.8 21.3 20.5 20.5 20.5H3.5C2.7 20.5 2 19.8 2 19Z",
        "questionmark.folder.fill": "M2 5C2 4.2 2.7 3.5 3.5 3.5H9.5L12 6H20.5C21.3 6 22 6.7 22 7.5V19C22 19.8 21.3 20.5 20.5 20.5H3.5C2.7 20.5 2 19.8 2 19ZM9 10.7H10.7C10.8 9 13.2 9 13.2 10.7C13.2 12 11.1 12.1 11.1 14.6H12.9C12.9 13 15 12.9 15 10.6C15 7.2 9.1 7.2 9 10.7ZO12 16.9 1.1",
        "wineglass.fill": "M6 1.5H18L17.3 8C17 11.5 15 13.4 12.9 13.8V20H16.5V22.5H7.5V20H11.1V13.8C9 13.4 7 11.5 6.7 8Z",
        // Naipes
        "suit.heart.fill": heart, "heart.fill": heart,
        "suit.diamond.fill": "M12 1.5L20 12L12 22.5L4 12Z",
        "suit.spade.fill": "M12 1.8C14 6 21.5 9.5 21.5 14.2C21.5 17 19.5 18.8 17.3 18.8C15.7 18.8 14.2 18 13.2 16.4C13.3 19 14 21 15.3 22.3H8.7C10 21 10.7 19 10.8 16.4C9.8 18 8.3 18.8 6.7 18.8C4.5 18.8 2.5 17 2.5 14.2C2.5 9.5 10 6 12 1.8Z",
        "suit.club.fill": "M12 1.8C14.7 1.8 16.8 3.9 16.8 6.5C16.8 7.7 16.4 8.7 15.7 9.6C16.1 9.4 16.7 9.3 17.3 9.3C20 9.3 22 11.4 22 13.9C22 16.5 19.9 18.5 17.4 18.5C15.7 18.5 14.1 17.6 13.2 16.2C13.3 19 14 21 15.3 22.3H8.7C10 21 10.7 19 10.8 16.2C9.9 17.6 8.3 18.5 6.6 18.5C4.1 18.5 2 16.5 2 13.9C2 11.4 4 9.3 6.7 9.3C7.3 9.3 7.9 9.4 8.3 9.6C7.6 8.7 7.2 7.7 7.2 6.5C7.2 3.9 9.3 1.8 12 1.8Z",
        // Formas
        "circle.fill": "O12 12 10.5", "square.fill": "R2.5 2.5 19 19 3", "triangle.fill": "M12 2.5L22.5 21H1.5Z",
        "hexagon.fill": hexagon, "star.fill": star, "rectangle.portrait.fill": "R5 2 14 20 2.5",
        "circle.lefthalf.filled": "M12 2C6.5 2 2 6.5 2 12C2 17.5 6.5 22 12 22Z", "circle.circle": "O12 12 4.5",
        "circle.grid.3x3.fill": "O5 5 2.7O12 5 2.7O19 5 2.7O5 12 2.7O12 12 2.7O19 12 2.7O5 19 2.7O12 19 2.7O19 19 2.7",
        "circle.hexagongrid": "O8 5 2.6O16 5 2.6O4 12 2.6O12 12 2.6O20 12 2.6O8 19 2.6O16 19 2.6",
        "square.grid.3x3.fill": "R2 2 5.6 5.6 1R9.2 2 5.6 5.6 1R16.4 2 5.6 5.6 1R2 9.2 5.6 5.6 1R9.2 9.2 5.6 5.6 1R16.4 9.2 5.6 5.6 1R2 16.4 5.6 5.6 1R9.2 16.4 5.6 5.6 1R16.4 16.4 5.6 5.6 1",
        "square.grid.3x3.topleft.filled": "R2 2 6.7 6.7 1", "checkerboard.rectangle": "M3 3H12V12H3ZM12 12H21V21H12Z",
        "seal.fill": "M12 1.5L14.8 4L18.5 3.5L19.5 7.2L22.8 9L21.3 12.5L22.8 16L19.2 17.5L18 21L14.4 20.4L12 22.8L9.6 20.4L6 21L4.8 17.5L1.2 16L2.7 12.5L1.2 9L4.5 7.2L5.5 3.5L9.2 4Z",
        "aqi.medium": "O12 12 2.6O12 5 2O18.1 8.5 2O18.1 15.5 2O12 19 2O5.9 15.5 2O5.9 8.5 2",
        "aqi.high": "O12 12 2.8O12 5 2.2O18.1 8.5 2.2O18.1 15.5 2.2O12 19 2.2O5.9 15.5 2.2O5.9 8.5 2.2O16.6 3.6 1.3O21.8 12 1.3O16.6 20.4 1.3O7.4 20.4 1.3O2.2 12 1.3O7.4 3.6 1.3",
        "cross.case.fill": "R2 7 20 14 2.5M8 7V5C8 3.6 8.8 3 10 3H14C15.2 3 16 3.6 16 5V7H14.2V5H9.8V7ZM10.8 10H13.2V12.8H16V15.2H13.2V18H10.8V15.2H8V12.8H10.8Z",
        "burst.fill": "M12 1L14.2 7L19.8 4.2L17 9.8L23 12L17 14.2L19.8 19.8L14.2 17L12 23L9.8 17L4.2 19.8L7 14.2L1 12L7 9.8L4.2 4.2L9.8 7Z",
        "shield.fill": shield, "shield.lefthalf.filled": "M12 2L3.5 5V11C3.5 16.5 7 20.3 12 22Z",
        "drop.fill": "M12 2C15.5 7 19 11 19 15C19 19 16 22 12 22C8 22 5 19 5 15C5 11 8.5 7 12 2Z",
        "drop.halffull": "M5 14H19C19.5 19 16 22 12 22C8 22 4.5 19 5 14Z",
        "bolt.fill": bolt, "house.fill": house,
        "house.and.flag.fill": "M9 7L17 14H15V21H11V16.5H7V21H3V14H1ZM14 2H21L19 4.5L21 7H15.5V11.5L14 10.2Z",
        "house.lodge.fill": "M12 3L22 13H19.5V21H14V15H10V21H4.5V13H2Z",
        "flag.fill": "M4 2.5H19.5L16.5 8L19.5 13.5H6.5V22H4Z",
        "arrowtriangle.up.fill": "M12 4L21.5 20H2.5Z", "arrowtriangle.down.fill": "M12 20L21.5 4H2.5Z",
        "arrowtriangle.left.fill": "M4 12L20 2.5V21.5Z", "arrowtriangle.right.fill": "M20 12L4 2.5V21.5Z",
        "arrowshape.right.fill": "M13 3.5L22 12L13 20.5V16H2V8H13Z",
        "arrow.left.and.right.righttriangle.left.righttriangle.right.fill": "M10 4V20H1ZM14 4V20H23Z",
        // Controles
        "play.fill": "M5 2.5L21 12L5 21.5Z", "pause.fill": "R5 3 5 18 1.2R14 3 5 18 1.2",
        "forward.fill": "M2 4.5L12 12L2 19.5ZM12 4.5L22 12L12 19.5Z", "forward.end.fill": "M3 3.5L16 12L3 20.5ZM17.5 3.5H20.5V20.5H17.5Z",
        "speaker.wave.2": speaker, "speaker.wave.3.fill": speaker, "speaker": speaker, "eye": "O12 12 3.3",
        "eye.fill": "M1.5 12C4 7.3 7.8 5 12 5C16.2 5 20 7.3 22.5 12C20 16.7 16.2 19 12 19C7.8 19 4 16.7 1.5 12ZO12 12 3.6",
        "lock.fill": "R4 10.5 16 11.5 2.5", "exclamationmark.triangle.fill": "M12 1.8L23 21.5H1ZM10.9 8.5H13.1V14.8H10.9ZM10.9 16.6H13.1V18.8H10.9Z",
        "gear": "M10.4 1.5H13.6L14.3 4.6L17 5.7L19.7 4L22 6.3L20.3 9L21.4 10.4L22.5 10.4V13.6L19.4 14.3L18.3 17L20 19.7L17.7 22L15 20.3L13.6 21.4V22.5H10.4L9.7 19.4L7 18.3L4.3 20L2 17.7L3.7 15L2.6 13.6L1.5 13.6V10.4L4.6 9.7L5.7 7L4 4.3L6.3 2L9 3.7L10.4 2.6ZO12 12 3.8",
        "gearshape.2": "M10.4 1.5H13.6L14.3 4.6L17 5.7L19.7 4L22 6.3L20.3 9L21.4 10.4L22.5 10.4V13.6L19.4 14.3L18.3 17L20 19.7L17.7 22L15 20.3L13.6 21.4V22.5H10.4L9.7 19.4L7 18.3L4.3 20L2 17.7L3.7 15L2.6 13.6L1.5 13.6V10.4L4.6 9.7L5.7 7L4 4.3L6.3 2L9 3.7L10.4 2.6ZO12 12 3.8",
        "lightbulb.fill": "M12 1.5C7.5 1.5 4.5 4.8 4.5 8.8C4.5 11.4 5.8 13 7.2 14.4C8.2 15.4 8.7 16.2 8.8 17.5H15.2C15.3 16.2 15.8 15.4 16.8 14.4C18.2 13 19.5 11.4 19.5 8.8C19.5 4.8 16.5 1.5 12 1.5ZM9 19H15V20.3C15 21.8 13.8 22.5 12 22.5C10.2 22.5 9 21.8 9 20.3Z",
        "person.fill": "O12 7 5M2.5 22C2.5 16.5 6.5 14 12 14C17.5 14 21.5 16.5 21.5 22Z",
        "person.2.fill": "O8.5 8 4M1 20.5C1 16 4 13.8 8.5 13.8C13 13.8 16 16 16 20.5ZO17.3 8.6 3.2M17.8 20.5H23C23 16.5 21 14.2 17.3 14.2C16.7 14.2 16.2 14.3 15.7 14.4C17.2 15.8 18 17.8 17.8 20.5Z",
        "person.3.fill": "O12 7.5 3.6M6 19.5C6 15.5 8.2 13.2 12 13.2C15.8 13.2 18 15.5 18 19.5ZO4.6 9 2.6M0.5 18.5C0.5 15.5 2 13.4 4.6 13.4C5.3 13.4 5.9 13.5 6.4 13.8C5 15.2 4.4 16.8 4.5 18.5ZO19.4 9 2.6M23.5 18.5C23.5 15.5 22 13.4 19.4 13.4C18.7 13.4 18.1 13.5 17.6 13.8C19 15.2 19.6 16.8 19.5 18.5Z",
        "tag.fill": "M2 2.5H11.5L22 13L13 22L2 11.5ZO7 7.3 1.7", "square.stack.fill": "R3 9 18 13 2.5R5 5.5 14 2 1R7 2 10 2 1",
        "square.stack.3d.up": "M12 2L22 7L12 12L2 7Z", "chart.line.uptrend.xyaxis": "O20 6 1.6",
        "music.note": "O7.5 18.5 3.5M9.2 4L19 2V7L11 8.7V18.5H9.2Z",
        "crown.fill": "M2 6L7.5 11L12 3L16.5 11L22 6L20 18H4ZM4 19.5H20V22H4Z",
        "building.columns.fill": "M12 1.5L22 7V9H2V7ZM4 10.5H7V18H4ZM10.5 10.5H13.5V18H10.5ZM17 10.5H20V18H17ZM2 19.5H22V22H2Z",
        "envelope.fill": "M2 5H22L12 13ZM1.5 7L12 15.3L22.5 7V19.5H1.5Z", "book.closed.fill": "M7 2H20V17H7C5.5 17 5.5 19.5 7 19.5H20V22H7C4.5 22 3.5 20 3.5 18V5.5C3.5 3.2 4.8 2 7 2Z",
        "shoeprints.fill": "M7 2C9.5 2 11 4.5 10.5 8L10 11H4.5L4 8C3.5 4.5 4.8 2 7 2ZM4.7 12.5H9.8C10 15 9 16.5 7.3 16.5C5.6 16.5 4.6 15 4.7 12.5ZM17 7.5C19.2 7.5 20.5 10 20 13.5L19.5 16.5H14L13.5 13.5C13 10 14.5 7.5 17 7.5ZM14.2 18H19.3C19.4 20.5 18.4 22 16.7 22C15 22 14 20.5 14.2 18Z",
        "road.lanes": "M6 2H9L6.5 22H1ZM15 2H18L23 22H17.5ZM11.2 3H12.8V8H11.2ZM11 10H13V15H11ZM10.7 17H13.3V22H10.7Z",
    ]

    private static let lines: [String: String] = [
        "lasso": "M12 14C6.5 14 3 11.8 3 8.5C3 5.2 6.5 3 12 3C17.5 3 21 5.2 21 8.5C21 11.8 17.5 14 12 14ZM7 13.2C4.5 14.5 5 17.5 8 17C10.5 16.6 10.5 20 8 21.5",
        "magnifyingglass": "M15.5 9.5C15.5 12.8 12.8 15.5 9.5 15.5C6.2 15.5 3.5 12.8 3.5 9.5C3.5 6.2 6.2 3.5 9.5 3.5C12.8 3.5 15.5 6.2 15.5 9.5ZM14 14L21 21",
        "arrow.triangle.swap": "M3 7H20M16 3L20 7L16 11M21 17H4M8 13L4 17L8 21",
        // Sinais
        "plus": "M12 4.5V19.5M4.5 12H19.5", "minus": "M4.5 12H19.5", "xmark": "M6 6L18 18M18 6L6 18", "checkmark": "M5 13L10 18L19 7",
        "equal": "M4.5 8.5H19.5M4.5 15.5H19.5", "plusminus": "M12 3V14M6.5 8.5H17.5M6.5 19H17.5",
        "questionmark": "M8 9C8 2.5 20 5 12 14.5M12 19V19.1", "exclamationmark": "M12 4V14M12 19V19.1",
        "number": "M9 4L7 20M17 4L15 20M4 9H20.5M3.5 15H20", "nosign": "O12 12 10M5 5L19 19",
        "chevron.left": "M15 5L8 12L15 19", "chevron.right": "M9 5L16 12L9 19", "chevron.up": "M5 15L12 8L19 15", "chevron.down": "M5 9L12 16L19 9",
        // Setas
        "arrow.up": "M12 20V4M5.5 10.5L12 4L18.5 10.5", "arrow.down": "M12 4V20M5.5 13.5L12 20L18.5 13.5",
        "arrow.left": "M20 12H4M10.5 5.5L4 12L10.5 18.5", "arrow.right": "M4 12H20M13.5 5.5L20 12L13.5 18.5",
        "arrow.down.right": "M6 6L18 18M9 18H18V9", "arrow.left.and.right": "M2.5 12H21.5M7 7L2.5 12L7 17M17 7L21.5 12L17 17",
        "arrow.up.arrow.down": "M7 20V4M3 8L7 4L11 8M17 4V20M13 16L17 20L21 16",
        "arrow.left.arrow.right": "M4 7H20M16 3L20 7L16 11M20 17H4M8 13L4 17L8 21",
        "arrow.down.right.and.arrow.up.left": "M3 3L10 10M10 4.5V10H4.5M21 21L14 14M14 19.5V14H19.5",
        "arrow.down.to.line": "M12 3V16M6.5 10.5L12 16L17.5 10.5M4 21H20", "arrow.up.to.line": "M12 21V8M6.5 13.5L12 8L17.5 13.5M4 3H20",
        "arrow.right.to.line": "M3 12H16M10.5 6.5L16 12L10.5 17.5M21 4V20",
        "arrow.uturn.backward": "M8 4L4 8L8 12M4 8H14C21.3 8 21.3 19 14 19H9", "arrow.uturn.forward": "M16 4L20 8L16 12M20 8H10C2.7 8 2.7 19 10 19H15",
        "arrow.uturn.up": "M4 8L8 4L12 8M8 4V14C8 21.3 19 21.3 19 14V9",
        "arrow.clockwise": "M20 4V9.5H14.5M19.5 9C18 5.8 15.2 4 12 4C7.5 4 4 7.6 4 12C4 16.4 7.5 20 12 20C15.7 20 18.8 17.6 19.7 14.2",
        "arrow.counterclockwise": "M4 4V9.5H9.5M4.5 9C6 5.8 8.8 4 12 4C16.5 4 20 7.6 20 12C20 16.4 16.5 20 12 20C8.3 20 5.2 17.6 4.3 14.2",
        "rotate.right": "M20 3V8H15M19.5 7.5C17.9 5.2 15.2 3.8 12 3.8C7.5 3.8 4 7.4 4 11.8C4 16.4 7.5 20 12 20C16.5 20 20 16.4 20 12",
        "rotate.left": "M4 3V8H9M4.5 7.5C6.1 5.2 8.8 3.8 12 3.8C16.5 3.8 20 7.4 20 11.8C20 16.4 16.5 20 12 20C7.5 20 4 16.4 4 12",
        "arrow.triangle.2.circlepath": "M20.5 4V9H15.5M3.5 20V15H8.5M20 9C18.5 6 15.5 4 12 4C8.3 4 5.2 6.4 4.2 10M4 15C5.5 18 8.5 20 12 20C15.7 20 18.8 17.6 19.8 14",
        "arrow.triangle.branch": "M12 21V13C12 9 6 10 6 4M12 13C12 9 18 10 18 4M3 7L6 3.5L9 7M15 7L18 3.5L21 7",
        "shuffle": "M2 6H6C12 6 12 18 18 18H21.5M2 18H6C12 18 12 6 18 6H21.5M18.5 3L21.5 6L18.5 9M18.5 15L21.5 18L18.5 21",
        "return": "M20 5V12H4M9 7L4 12L9 17", "arrow.left.and.right.righttriangle.left.righttriangle.right": "M9 5V19H1.5ZM15 5V19H22.5ZM12 2V5M12 9V11M12 15V17M12 21V22",
        // Formas
        "circle": "O12 12 9.5", "circle.circle": "O12 12 9.5", "circle.lefthalf.filled": "O12 12 9.5", "square": "R3.5 3.5 17 17 3",
        "triangle": "M12 3.5L21.5 20H2.5Z", "star": "M12 2.8L14.9 9L21.6 9.7L16.6 14.2L18 20.8L12 17.4L6 20.8L7.4 14.2L2.4 9.7L9.1 9Z",
        "heart": "M12 20C5.8 15 3 12 3 8.4C3 5.8 5 4 7.4 4C9.4 4 11 5.2 12 7C13 5.2 14.6 4 16.6 4C19 4 21 5.8 21 8.4C21 12 18.2 15 12 20Z",
        "suit.spade": "M12 3C14 7 20.5 10 20.5 14.2C20.5 18 15.5 19 13 15.5L14 21H10L11 15.5C8.5 19 3.5 18 3.5 14.2C3.5 10 10 7 12 3Z",
        "shield": "M12 3L19.5 5.7V11C19.5 16 16.4 19.4 12 21C7.6 19.4 4.5 16 4.5 11V5.7Z", "shield.lefthalf.filled": "M12 3L19.5 5.7V11C19.5 16 16.4 19.4 12 21C7.6 19.4 4.5 16 4.5 11V5.7Z",
        "drop": "M12 3C15.2 7.6 18 11.3 18 15C18 18.5 15.4 21 12 21C8.6 21 6 18.5 6 15C6 11.3 8.8 7.6 12 3Z",
        "drop.halffull": "M12 3C15.2 7.6 18 11.3 18 15C18 18.5 15.4 21 12 21C8.6 21 6 18.5 6 15C6 11.3 8.8 7.6 12 3Z", "drop.triangle": "M12 8C14 11 15.5 13 15.5 15C15.5 17 14 18.3 12 18.3C10 18.3 8.5 17 8.5 15C8.5 13 10 11 12 8ZM12 2L22.5 21.5H1.5Z",
        "bolt": "M13.5 3L5.5 13.5H11.5L10.5 21L18.5 10.5H12.5Z", "house": "M3 11.5L12 4L21 11.5M5.5 10V20H18.5V10",
        "burst": "M12 2.5L14 8L19 5L16 10L21.5 12L16 14L19 19L14 16L12 21.5L10 16L5 19L8 14L2.5 12L8 10L5 5L10 8Z",
        "circle.dashed": "M9 2.9L11 2.5M15 3L17 4M20 7L21 9M21.5 12V14M19.5 18L18 19.5M14.5 21L12.5 21.5M9 21L7 20M4 17L3 15M2.5 12V10M4.5 6L6 4.5",
        "circle.dotted": "M12 2.5V2.6M17 4V4.1M20.5 8V8.1M21.5 12.5V12.6M19.5 17.5V17.6M15 21V21.1M10 21.3V21.4M5.5 19V19.1M2.8 14.5V14.6M3 9.5V9.6M6 5V5.1",
        "square.grid.2x2": "R3 3 7.5 7.5 1.5R13.5 3 7.5 7.5 1.5R3 13.5 7.5 7.5 1.5R13.5 13.5 7.5 7.5 1.5",
        "square.grid.3x3": "R3 3 18 18 2M9 3V21M15 3V21M3 9H21M3 15H21", "square.grid.3x3.topleft.filled": "R3 3 18 18 2M9 3V21M15 3V21M3 9H21M3 15H21",
        "checkerboard.rectangle": "R3 3 18 18 1", "rectangle.stack": "R3 9 18 12 2M5.5 5.5H18.5M8 2.5H16",
        "rectangle.portrait.on.rectangle.portrait": "R3 7 11 15 2M8 3H18C20 3 21 4 21 6V17M17.5 18H19", "square.on.square.dashed": "R3 8 13 13 2M8 4.5V4.4M12 3H14M18 3H19.5M21 6V8M21 12V14M20 17.5V17.6",
        "square.3.layers.3d": "M12 2.5L21.5 7.5L12 12.5L2.5 7.5ZM2.5 12L12 17L21.5 12M2.5 16.5L12 21.5L21.5 16.5",
        "square.stack.3d.up": "M2.5 12L12 17L21.5 12M2.5 16.5L12 21.5L21.5 16.5", "square.stack.3d.down.right.fill": "M12 2.5L21 7V16.5L12 21.5L3 16.5V7ZM3 7L12 12L21 7M12 12V21.5",
        "road.lanes.curved.right": "M4 22C4 12 9 6 19 5M12 22C12 17 15 14 21 13M8 22C8 19 9 16.5 10 15M13 11C14.5 10 16 9.5 18 9",
        "point.topleft.down.to.point.bottomright.curvepath": "O5 5 2.5O19 19 2.5M7.5 5H15C20 5 20 12 15 12H9C4 12 4 19 9 19H16.5",
        // Controles
        "speaker.wave.2": "M15 9C16.3 10.7 16.3 13.3 15 15M18 6C21 9.5 21 14.5 18 18", "speaker.wave.3.fill": "M14.5 9.5C15.5 11 15.5 13 14.5 14.5M17 7C19.2 10 19.2 14 17 17M19.5 4.5C23.5 9 23.5 15 19.5 19.5",
        "lock.fill": "M7.5 11V7.5C7.5 1.5 16.5 1.5 16.5 7.5V11", "eye": "M2 12C4.5 7.8 8 5.7 12 5.7C16 5.7 19.5 7.8 22 12C19.5 16.2 16 18.3 12 18.3C8 18.3 4.5 16.2 2 12Z",
        "lightbulb": "M9.5 17C9.5 13 1 3 12 3C23 3 14.5 13 14.5 17ZM10 20.5H14",
        "forward": "M3 5.5L11 12L3 18.5ZM12.5 5.5L20.5 12L12.5 18.5Z", "clock": "O12 12 9.5M12 6.5V12L16 14.5",
        "line.3.horizontal": "M4 6.5H20M4 12H20M4 17.5H20", "list.bullet": "M9 6H20.5M9 12H20.5M9 18H20.5M4 6V6.1M4 12V12.1M4 18V18.1",
        "list.number": "M10 6H20.5M10 12H20.5M10 18H20.5M3.5 5L5 4V8M3.5 11H6L3.5 14H6M3.5 16.5H6V20H3.5",
        "slider.horizontal.3": "M3 6H13M18 6H21M3 12H6M11 12H21M3 18H13M18 18H21O15.5 6 2.3O8.5 12 2.3O15.5 18 2.3",
        "plus.magnifyingglass": "O10 10 7M15.2 15.2L21.5 21.5M10 7V13M7 10H13", "minus.magnifyingglass": "O10 10 7M15.2 15.2L21.5 21.5M7 10H13",
        "scope": "O12 12 7.5M12 1.5V7.5M12 16.5V22.5M1.5 12H7.5M16.5 12H22.5", "target": "O12 12 10O12 12 6O12 12 2",
        "pencil": "M4 20L5 15.5L16.5 4L20 7.5L8.5 19ZM14 6.5L17.5 10", "pencil.line": "M4 17L5 13L14.5 3.5L17.5 6.5L8 16ZM3 21H21",
        "eraser": "M9 20H20M13 5L20 12L12 20H8L3.5 15.5ZM8.5 10L15.5 17", "trash": "M4 6H20M9 6V3.5H15V6M6 6L7 21H17L18 6M10 10V17M14 10V17",
        "scissors": "O6 6 3O6 18 3M8.5 8L20 19M8.5 16L20 5", "link": "M10 14C7 11 10.5 7 13 4.5C17 1 23 7 19.5 11L16.5 14M14 10C17 13 13.5 17 11 19.5C7 23 1 17 4.5 13L7.5 10",
        "doc.on.doc": "R3 7 12 15 2M8 3.5H17C19 3.5 20.5 5 20.5 7V17.5", "tray": "M3 13L6 4H18L21 13V20H3ZM3 13H8L9.5 16H14.5L16 13H21",
        "tray.and.arrow.down": "M3 14V20H21V14M12 3V14.5M7.5 10L12 14.5L16.5 10", "desktopcomputer": "R2 3.5 20 13 2M12 16.5V21M7.5 21H16.5",
        "music.note.list": "M3 5H12M3 10H12M3 15H8M17 17V5L21 7.5O14.7 17.5 2.5", "character.cursor.ibeam": "M4 18L8.5 6L13 18M5.7 14H11.3M18 5V19M16 4H20M16 20H20",
        "textformat.123": "M3 8L5.5 6V18M9.5 8.5C9.5 5 14.5 5.5 14 9C13.7 11 9.5 14.5 9.5 18H14.5M17.5 6H22L19.5 11C23 11.5 22.5 18 17.5 17.5",
        "chart.line.uptrend.xyaxis": "M3 3V21H21M6.5 16L11 11L14 13.5L20 6", "door.left.hand.open": "M3 21.5H21M6 21.5V3H18V21.5M6 3L13 6V21.5M10.3 13V13.1",
        "map": "M3 6L9 3.5L15 6.5L21 4V18L15 20.5L9 17.5L3 20ZM9 3.5V17.5M15 6.5V20.5", "stairs": "M2.5 20.5H7V16H11.5V11.5H16V7H21.5",
        "water.waves": "M2 7Q4.5 4 7 7Q9.5 10 12 7Q14.5 4 17 7Q19.5 10 22 7M2 13Q4.5 10 7 13Q9.5 16 12 13Q14.5 10 17 13Q19.5 16 22 13M2 19Q4.5 16 7 19Q9.5 22 12 19Q14.5 16 17 19Q19.5 22 22 19",
        "wifi.exclamationmark": "M2 9C8 3.5 16 3.5 22 9M5.5 13C9 9.7 15 9.7 18.5 13M12 13V17.5M12 21V21.1",
        "sun.max": "O12 12 4.5M12 1.5V4M12 20V22.5M1.5 12H4M20 12H22.5M4.6 4.6L6.3 6.3M17.7 17.7L19.4 19.4M19.4 4.6L17.7 6.3M6.3 17.7L4.6 19.4",
        "smoke": "M5 20H17M4 16H20M7 12H21M5 8H15M10 4H19", "wand.and.rays": "M3 21L13 11M15.5 3V5.5M15.5 13V15.5M9.5 9H12M19 9H21.5M19.5 5L18 6.5",
        "hourglass": "M5 2.5H19M5 21.5H19M7 2.5C7 8 11 10 11 12C11 14 7 16 7 21.5M17 2.5C17 8 13 10 13 12C13 14 17 16 17 21.5",
        "person.2": "O8.5 8 3.7M2 20C2 16 4.5 14.3 8.5 14.3C12.5 14.3 15 16 15 20M15.5 4.8C19.5 4.5 20 11 16 11.3M18 14.5C20.5 15.3 22 17 22 20",
        "person.3": "O12 7.5 3.2M6.5 19.5C6.5 15.8 8.6 13.8 12 13.8C15.4 13.8 17.5 15.8 17.5 19.5O4.7 9 2.2O19.3 9 2.2M1 17.5C1 15.5 2 14 4 13.6M23 17.5C23 15.5 22 14 20 13.6",
    ]

    /// Cada figura e o emoji que a mostra.
    static let pictures: [String: String] = [
        "airplane": "✈", "airplane.departure": "🛫", "bus.fill": "🚌", "flask.fill": "🧪",
        "bag.fill": "🛍", "bag": "🛍", "banknote.fill": "💵", "basket.fill": "🧺", "bed.double": "🛏", "binoculars.fill": "🔭", "bird": "🐦",
        "birthday.cake.fill": "🎂", "book.fill": "📖", "briefcase.fill": "💼", "bubble.left.and.bubble.right.fill": "💬",
        "camera.macro": "🌼", "car.fill": "🚗", "car.2.fill": "🚘", "carrot.fill": "🥕", "cart.fill": "🛒", "centsign": "¢", "chair.fill": "🪑",
        "cloud.bolt.rain.fill": "⛈", "cross.fill": "✚", "dice": "🎲", "dollarsign": "$", "dumbbell.fill": "🏋", "envelope.badge": "📩",
        "figure.boxing": "🥊", "figure.climbing": "🧗", "figure.dance": "💃", "figure.jumprope": "🤸", "figure.run": "🏃",
        "figure.socialdance": "👯", "figure.walk": "🚶", "fish.fill": "🐟", "flag.checkered": "🏁", "flame.fill": "🔥", "fork.knife": "🍴",
        "gift.fill": "🎁", "hammer.fill": "🔨", "hand.raised.fill": "✋", "hand.thumbsup.fill": "👍",
        "hand.wave.fill": "👋", "hands.and.sparkles.fill": "🙌", "hands.clap.fill": "👏", "hat.widebrim.fill": "👒", "ladybug.fill": "🐞",
        "leaf.fill": "🍃", "lightbulb.max.fill": "💡", "medal.fill": "🏅", "megaphone.fill": "📣", "moon.stars.fill": "🌙", "moon.zzz.fill": "💤",
        "newspaper.fill": "📰", "paintbrush.fill": "🖌", "paintpalette.fill": "🎨", "party.popper.fill": "🎉", "pawprint.fill": "🐾",
        "person.fill.questionmark": "👤", "sailboat": "⛵", "scroll.fill": "📜", "checkmark.seal.fill": "✅", "shippingbox.fill": "📦",
        "shoe.fill": "👟", "sparkles": "✨", "takeoutbag.and.cup.and.straw.fill": "🍔", "tent.fill": "⛺", "theatermasks.fill": "🎭",
        "ticket.fill": "🎫", "tram.fill": "🚋", "tree.fill": "🌳", "trophy.fill": "🏆", "tshirt.fill": "👕", "umbrella.fill": "☂",
        "wallet.bifold.fill": "👛", "wand.and.stars": "🪄", "wrench.adjustable.fill": "🔧", "circle.hexagongrid.fill": "🍇",
    ]
}

/// Os nomes com desenho próprio, para a janela de prova.
public enum Icons { public static let names: [String] = (Array(SymbolShapes.all.keys) + SymbolShapes.pictures.keys).sorted() }
