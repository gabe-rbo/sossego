import SuiteCore
import SwiftUI

/// Linhas de formulário para escolher o adversário e o nível. Use em `optionsForm`.
public struct OpponentPicker: View {
    @Binding private var opponent: Opponent
    /// Guardado para voltar ao mesmo nível depois de passar por "Duas pessoas".
    @State private var lastLevel: ComputerLevel

    public init(_ opponent: Binding<Opponent>) {
        _opponent = opponent
        _lastLevel = State(initialValue: opponent.wrappedValue.level ?? .casual)
    }

    public var body: some View {
        // Em sala, o adversário é quem entrar.
        if !RoomCenter.shared.isActive {
            Picker("Adversário", selection: isComputer) {
                Text("Computador").tag(true)
                Text("Duas pessoas").tag(false)
            }
        }
        if !RoomCenter.shared.isActive, opponent.level != nil { LevelPicker(level) }
    }

    private var isComputer: Binding<Bool> {
        Binding { opponent.level != nil } set: { opponent = $0 ? .computer(lastLevel) : .person }
    }

    private var level: Binding<ComputerLevel> {
        Binding { opponent.level ?? lastLevel } set: {
            lastLevel = $0
            opponent = .computer($0)
        }
    }
}

/// Só o nível, para jogos em que os outros lugares são sempre do computador, como o buraco.
public struct LevelPicker: View {
    @Binding private var level: ComputerLevel

    public init(_ level: Binding<ComputerLevel>) { _level = level }

    public var body: some View {
        Picker("Nível", selection: $level) {
            ForEach(ComputerLevel.allCases, id: \.self) { Text($0.name).tag($0) }
        }
    }
}
