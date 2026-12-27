import Foundation
import SwiftCrossUI

/// Uma opção de um `Picker`: o texto e o valor.
public struct PickerItem {
    let title: String
    let value: AnyHashable
}

/// O que pode ficar dentro de um `Picker`.
@MainActor public protocol PickerContent { var pickerItems: [PickerItem] { get } }

public struct TaggedText: View, PickerContent {
    let text: Text
    let value: AnyHashable
    public var body: some View { text }
    public var pickerItems: [PickerItem] { [PickerItem(title: text.string, value: value)] }
    /// Uma opção não tem dica própria no Windows; a do seletor inteiro continua valendo.
    public func help(_ text: String) -> TaggedText { self }
}

extension Text {
    @MainActor public func tag<V: Hashable>(_ value: V) -> TaggedText { TaggedText(text: self, value: value) }
}

public struct PickerItems: PickerContent { public let pickerItems: [PickerItem] }

@MainActor @resultBuilder public enum PickerBuilder {
    public static func buildExpression(_ content: any PickerContent) -> PickerItems { PickerItems(pickerItems: content.pickerItems) }
    public static func buildExpression(_ divider: Divider) -> PickerItems { PickerItems(pickerItems: []) }
    public static func buildBlock(_ parts: PickerItems...) -> PickerItems { PickerItems(pickerItems: parts.flatMap(\.pickerItems)) }
    public static func buildOptional(_ part: PickerItems?) -> PickerItems { part ?? PickerItems(pickerItems: []) }
    public static func buildEither(first: PickerItems) -> PickerItems { first }
    public static func buildEither(second: PickerItems) -> PickerItems { second }
    public static func buildArray(_ parts: [PickerItems]) -> PickerItems { PickerItems(pickerItems: parts.flatMap(\.pickerItems)) }
}

public struct Picker<Value: Hashable>: View {
    private let title: String
    private let selection: Binding<Value>
    private let items: [PickerItem]
    @Environment(\.arePickerLabelsHidden) private var isLabelHidden

    public init(_ title: String, selection: Binding<Value>, @PickerBuilder content: () -> PickerItems) {
        self.title = title
        self.selection = selection
        items = content().pickerItems
    }

    public var body: some View {
        // Dois textos iguais são duas opções diferentes, por isso a escolha é pela posição.
        let choices = items.indices.map { Choice(index: $0, title: items[$0].title) }
        let chosen = Binding<Choice?>(
            get: { choices.first { items[$0.index].value == AnyHashable(selection.wrappedValue) } },
            set: { choice in
                if let choice, let value = items[choice.index].value.base as? Value { selection.wrappedValue = value }
            })
        if isLabelHidden {
            SwiftCrossUI.Picker(of: choices, selection: chosen)
        } else {
            FormRow(title: title) { SwiftCrossUI.Picker(of: choices, selection: chosen) }
        }
    }

    private struct Choice: Equatable, CustomStringConvertible {
        let index: Int
        let title: String
        var description: String { title }
    }
}

/// O nome à esquerda e o controle à direita, alinhados entre as linhas de um formulário.
struct FormRow<Control: View>: View {
    let title: String
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
            Spacer(minLength: 12)
            control
        }
    }
}

extension EnvironmentValues {
    @Entry var arePickerLabelsHidden = false
}

extension View {
    public func labelsHidden() -> some View { environment(\.arePickerLabelsHidden, true).labelsHidden(true) }
}

public struct Form<Content: View>: View {
    private let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View { VStack(alignment: .leading, spacing: 10) { content } }
}

public enum FormStyle: Sendable { case automatic, columns, grouped }
extension View {
    public func formStyle(_ style: FormStyle) -> some View { self }
}

public struct ForEach<Data: RandomAccessCollection, ID: Hashable, Content> {
    let data: Data
    let id: KeyPath<Data.Element, ID>
    let content: (Data.Element) -> Content
}

extension ForEach: View where Content: View {
    public var body: some View { SwiftCrossUI.ForEach(data, id: id) { content($0) } }
}

extension ForEach: PickerContent where Content: PickerContent {
    public var pickerItems: [PickerItem] { data.flatMap { content($0).pickerItems } }
}

extension ForEach where Content: View {
    public init(_ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder content: @escaping (Data.Element) -> Content) {
        (self.data, self.id, self.content) = (data, id, content)
    }
}

extension ForEach where Content: View, Data.Element: Identifiable, ID == Data.Element.ID {
    public init(_ data: Data, @ViewBuilder content: @escaping (Data.Element) -> Content) {
        (self.data, id, self.content) = (data, \.id, content)
    }
}

extension ForEach where Content: View, Data == Range<Int>, ID == Int {
    public init(_ data: Range<Int>, @ViewBuilder content: @escaping (Int) -> Content) {
        (self.data, id, self.content) = (data, \.self, content)
    }
}

// O construtor de views embrulha cada opção nestes tipos.
extension TupleView1: PickerContent where View0: PickerContent {
    public var pickerItems: [PickerItem] { view0.pickerItems }
}

extension Slider {
    /// O nome só existe para quem lê a tela em voz alta. O valor é arredondado ao passo antes de chegar a quem usa.
    public init<Label: View>(
        value: Binding<Double>, in range: ClosedRange<Double>, step: Double, @ViewBuilder label: () -> Label
    ) {
        self.init(value: Binding(get: { value.wrappedValue }, set: { new in
            let snapped = range.lowerBound + ((new - range.lowerBound) / step).rounded() * step
            value.wrappedValue = min(range.upperBound, max(range.lowerBound, snapped))
        }), in: range)
    }
}
