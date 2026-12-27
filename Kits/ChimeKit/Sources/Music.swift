import SuiteCore

/// Músicas próprias da suíte. Harmonia, ritmo e forma são escritos aqui; a melodia é composta enquanto toca, a
/// partir de um motivo, então a música não tem emenda nem se repete igual.
///
/// As três cabem na escala ré, mi, fá♯, lá, si, a mesma dos efeitos.
public enum Music: String, CaseIterable, Sendable {
    /// Piano com feltro, devagar e com silêncios. Em ré maior.
    case felt
    /// Marimbas que se cruzam sobre um fundo contínuo. Em lá maior.
    case line
    /// Violão de náilon com balanço e vibrafone. Em sol maior.
    case porch
}

struct Note {
    var instrument: Instrument
    var pitch: Int
    /// Em tempos, a partir do começo do compasso.
    var beat: Double
    var beats: Double
    var velocity: Double
    var pan = 0.0
}

struct Chord {
    let bass: Int
    let voicing: [Int]
    /// Classes de altura que a melodia pode usar.
    let scale: [Int]

    /// Uma nota longa meio tom acima de uma nota do acorde soa como erro.
    func clashes(_ pitch: Int) -> Bool {
        voicing.contains { (pitch - $0) % 12 == 1 } || (pitch - bass) % 12 == 1
    }
}

/// Escreve a música compasso a compasso. A mesma semente dá sempre a mesma música.
struct Composer {
    let music: Music
    private var random: SeededGenerator
    private(set) var bar = 0
    private var melody = 74
    private var motif: [(beat: Double, step: Int)] = []

    init(_ music: Music, seed: UInt64) {
        self.music = music
        random = SeededGenerator(seed: seed)
    }

    var secondsPerBeat: Double {
        switch music {
        case .felt: 60.0 / 66
        case .line: 60.0 / 100
        case .porch: 60.0 / 78
        }
    }

    static let beatsPerBar = 4

    mutating func nextBar() -> [Note] {
        defer { bar += 1 }
        let notes = switch music {
        case .felt: felt()
        case .line: line()
        case .porch: porch()
        }
        // Mãos não são relógios: até 9 ms de folga, e nunca antes do compasso.
        return notes.map { note in
            var note = note
            if note.instrument != .pad {
                note.beat = max(0, note.beat + (unit() - 0.4) * 0.015 / secondsPerBeat)
                note.velocity = min(1, max(0.05, note.velocity * (0.93 + 0.14 * unit())))
            }
            return note
        }
    }

    private mutating func unit() -> Double { Double(random.int(below: 1 << 20)) / Double(1 << 20) }

    // MARK: Harmonia

    private static let dMajor = [2, 4, 6, 7, 9, 11, 1]
    private static let gMinorColor = [2, 4, 7, 9, 10, 0]
    private static let gMajor = [7, 9, 11, 0, 2, 4, 6]
    private static let aMajor = [9, 11, 1, 2, 4, 6, 8]

    private static let feltVerse = [
        Chord(bass: 38, voicing: [57, 61, 64, 66], scale: dMajor),
        Chord(bass: 35, voicing: [57, 62, 64, 66], scale: dMajor),
        Chord(bass: 43, voicing: [59, 62, 66, 69], scale: dMajor),
        Chord(bass: 43, voicing: [58, 62, 64, 69], scale: gMinorColor),
        Chord(bass: 42, voicing: [57, 62, 64, 69], scale: dMajor),
        Chord(bass: 40, voicing: [55, 59, 62, 66], scale: dMajor),
        Chord(bass: 34, voicing: [57, 62, 64, 65], scale: [2, 4, 5, 9, 10, 0]),
        Chord(bass: 33, voicing: [55, 59, 62, 64], scale: dMajor),
    ]
    private static let feltBridge = [
        Chord(bass: 42, voicing: [57, 61, 64, 68], scale: aMajor),
        Chord(bass: 43, voicing: [59, 62, 66, 69], scale: dMajor),
        Chord(bass: 36, voicing: [59, 62, 64, 67], scale: gMajor),
        Chord(bass: 35, voicing: [55, 62, 67, 69], scale: gMajor),
        Chord(bass: 40, voicing: [55, 59, 62, 66], scale: dMajor),
        Chord(bass: 42, voicing: [57, 61, 64, 69], scale: dMajor),
        Chord(bass: 43, voicing: [58, 62, 64, 69], scale: gMinorColor),
        Chord(bass: 33, voicing: [55, 59, 62, 64], scale: dMajor),
    ]
    private static let lineChords = [
        Chord(bass: 45, voicing: [57, 61, 64, 71], scale: aMajor),
        Chord(bass: 42, voicing: [57, 61, 64, 68], scale: aMajor),
        Chord(bass: 38, voicing: [57, 61, 64, 66], scale: aMajor),
        Chord(bass: 40, voicing: [57, 59, 64, 66], scale: aMajor),
        Chord(bass: 37, voicing: [56, 59, 64, 66], scale: aMajor),
        Chord(bass: 38, voicing: [57, 61, 64, 68], scale: aMajor),
        Chord(bass: 43, voicing: [59, 62, 66, 69], scale: dMajor),
        Chord(bass: 40, voicing: [57, 59, 62, 66], scale: dMajor),
    ]
    private static let porchVerse = [
        Chord(bass: 43, voicing: [59, 62, 64, 69], scale: gMajor),
        Chord(bass: 47, voicing: [57, 62, 66, 69], scale: gMajor),
        Chord(bass: 48, voicing: [59, 62, 64, 67], scale: gMajor),
        Chord(bass: 48, voicing: [57, 62, 63, 67], scale: [7, 9, 0, 2, 3, 5]),
        Chord(bass: 40, voicing: [55, 59, 62, 66], scale: gMajor),
        Chord(bass: 45, voicing: [55, 61, 64, 66], scale: dMajor),
        Chord(bass: 45, voicing: [55, 60, 64, 71], scale: gMajor),
        Chord(bass: 38, voicing: [57, 60, 64, 67], scale: gMajor),
    ]
    private static let porchBridge = [
        Chord(bass: 40, voicing: [55, 59, 62, 66], scale: gMajor),
        Chord(bass: 39, voicing: [55, 58, 62, 65], scale: [3, 5, 7, 10, 0, 2]),
        Chord(bass: 38, voicing: [55, 59, 64, 69], scale: gMajor),
        Chord(bass: 48, voicing: [57, 62, 63, 67], scale: [7, 9, 0, 2, 3, 5]),
        Chord(bass: 47, voicing: [57, 62, 66, 69], scale: gMajor),
        Chord(bass: 48, voicing: [59, 62, 64, 67], scale: gMajor),
        Chord(bass: 45, voicing: [55, 60, 64, 71], scale: gMajor),
        Chord(bass: 38, voicing: [57, 60, 64, 67], scale: gMajor),
    ]

    // MARK: Melodia

    private static let rhythms: [[Double]] = [[0, 1.5, 2], [0.5, 1, 2.5], [0, 2, 2.5], [1, 1.5, 2, 3], [0, 3], [1.5, 2]]

    /// Dois compassos usam o mesmo motivo em acordes diferentes; depois ele muda.
    private mutating func phrase(over chord: Chord, range: ClosedRange<Int>, isNew: Bool) -> [(beat: Double, pitch: Int)] {
        if isNew || motif.isEmpty {
            let rhythm = random.element(of: Self.rhythms) ?? [0]
            motif = rhythm.map { ($0, [-2, -1, -1, 1, 1, 2, 3][random.int(below: 7)]) }
        }
        let ladder = range.filter { chord.scale.contains($0 % 12) }
        var place = ladder.indices.min { abs(ladder[$0] - melody) < abs(ladder[$1] - melody) } ?? 0
        return motif.enumerated().map { index, item in
            place = min(ladder.count - 1, max(0, place + item.step))
            // A melodia volta para o meio em vez de se prender numa ponta.
            if place == 0 { place = 2 } else if place == ladder.count - 1 { place -= 2 }
            let isLong = index == motif.count - 1 || motif[index + 1].beat - item.beat >= 1
            if isLong {
                let near = ladder.indices.filter { !chord.clashes(ladder[$0]) }
                place = near.min { abs($0 - place) < abs($1 - place) } ?? place
            }
            melody = ladder[place]
            return (item.beat, melody)
        }
    }

    // MARK: Peças

    /// Forma de 40 compassos: tema, tema, ponte, tema e um respiro quase sem melodia.
    private mutating func felt() -> [Note] {
        let section = bar / 8 % 5, place = bar % 8
        let chord = (section == 2 ? Self.feltBridge : Self.feltVerse)[place]
        let isResting = section == 4
        var notes = [Note(instrument: .felt, pitch: chord.bass, beat: 0, beats: 4.2, velocity: 0.46, pan: -0.2)]
        if chord.bass < 40, !isResting {
            notes.append(Note(instrument: .felt, pitch: chord.bass + 12, beat: 2, beats: 2.2, velocity: 0.26, pan: -0.2))
        }
        // O acorde se abre de baixo para cima, às vezes devagar.
        let spread = isResting ? 0.5 : place % 4 == 3 ? 0.5 : 0.06
        let entry = place % 2 == 0 ? 0.5 : 1.0
        for (index, pitch) in chord.voicing.enumerated() {
            notes.append(Note(instrument: .felt, pitch: pitch, beat: entry + Double(index) * spread, beats: 3.9 - entry,
                              velocity: 0.27 + 0.03 * Double(index), pan: -0.1))
        }
        if section >= 1 || place >= 4 {
            for pitch in chord.voicing.prefix(3) {
                notes.append(Note(instrument: .pad, pitch: pitch, beat: 0, beats: 4, velocity: 0.55))
            }
        }
        if !isResting, place != 7 {
            let line = phrase(over: chord, range: 69...85, isNew: place % 4 == 0)
            for (index, item) in line.enumerated() {
                let next = index + 1 < line.count ? line[index + 1].beat : 4.1
                notes.append(Note(instrument: .felt, pitch: item.pitch, beat: item.beat, beats: next - item.beat + 0.3,
                                  velocity: 0.5 - 0.03 * Double(index), pan: 0.15))
            }
        }
        return notes
    }

    /// Cada acorde dura dois compassos. As vozes entram e saem em ondas de 16 compassos.
    private mutating func line() -> [Note] {
        let chord = Self.lineChords[bar / 2 % 8]
        let wave = bar / 16 % 4, place = bar % 16
        let hasSecond = wave != 3 && (bar >= 2), hasBass = wave != 3 && (bar >= 4), hasMelody = wave % 2 == 0 && place >= 6
        var notes: [Note] = []
        if bar % 2 == 0 {
            for pitch in chord.voicing {
                notes.append(Note(instrument: .pad, pitch: pitch, beat: 0, beats: 8, velocity: 0.8))
            }
        }
        let first = [0, 2, 1, 3, 2, 1, 3, nil], second = [3, nil, 1, 2, nil, 0]
        for step in 0..<8 {
            // Oito contra seis: o encontro das duas só se repete a cada três compassos.
            let accent = step % 4 == 0 ? 0.08 : 0
            if let index = first[step] {
                notes.append(Note(instrument: .mallet, pitch: chord.voicing[index], beat: Double(step) / 2, beats: 1.4,
                                  velocity: 0.4 + accent, pan: -0.45))
            }
            if hasSecond, let index = second[(bar * 8 + step) % 6] {
                notes.append(Note(instrument: .mallet, pitch: chord.voicing[index] + 12, beat: Double(step) / 2 + 0.25,
                                  beats: 1, velocity: 0.26, pan: 0.5))
            }
        }
        if hasBass {
            notes.append(Note(instrument: .bass, pitch: chord.bass, beat: 0, beats: 1.6, velocity: 0.5))
            notes.append(Note(instrument: .bass, pitch: chord.bass, beat: 2.5, beats: 1.2, velocity: 0.38))
        }
        if hasMelody, bar % 2 == 0 {
            for item in phrase(over: chord, range: 73...88, isNew: bar % 8 == 0) {
                notes.append(Note(instrument: .vibes, pitch: item.pitch, beat: item.beat, beats: 3, velocity: 0.4, pan: 0.1))
            }
        }
        return notes
    }

    private mutating func porch() -> [Note] {
        let section = bar / 8 % 4, place = bar % 8
        let chord = (section == 2 ? Self.porchBridge : Self.porchVerse)[place]
        var notes: [Note] = []
        // O polegar marca os tempos, um pouco antecipado no fim; os dedos respondem fora deles.
        let fifth = chord.bass + 7 > 50 ? chord.bass - 5 : chord.bass + 7
        for (beat, pitch, velocity) in [(0.0, chord.bass, 0.52), (1.75, fifth, 0.3), (2.0, fifth, 0.42)] {
            if beat == 1.75, place % 2 == 0 { continue }
            notes.append(Note(instrument: .nylon, pitch: pitch, beat: beat, beats: 1.7, velocity: velocity, pan: -0.15))
        }
        let hits = place % 2 == 0 ? [0.5, 1.25, 2.5, 3.25] : [0.25, 1.0, 1.5, 2.75, 3.5]
        for (order, beat) in hits.enumerated() {
            for (index, pitch) in chord.voicing.enumerated() {
                notes.append(Note(instrument: .nylon, pitch: pitch, beat: beat + Double(index) * 0.012, beats: 0.62,
                                  velocity: (order % 2 == 0 ? 0.33 : 0.27) + 0.015 * Double(index), pan: -0.05))
            }
        }
        if bar >= 2 {
            notes.append(Note(instrument: .bass, pitch: chord.bass - (chord.bass > 45 ? 12 : 0), beat: 0, beats: 1.5, velocity: 0.34))
            notes.append(Note(instrument: .bass, pitch: chord.bass - (chord.bass > 45 ? 12 : 0), beat: 2, beats: 1.5, velocity: 0.26))
        }
        if section != 3, place % 4 != 3, bar >= 2 {
            for item in phrase(over: chord, range: 71...86, isNew: place % 4 == 0 || motif.isEmpty) {
                notes.append(Note(instrument: .vibes, pitch: item.pitch, beat: item.beat, beats: 1.6, velocity: 0.42, pan: 0.3))
            }
        }
        return notes
    }
}
