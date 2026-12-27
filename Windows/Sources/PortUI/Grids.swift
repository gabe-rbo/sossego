import Foundation
import PortDraw
@_spi(Backends) import SwiftCrossUI

// O SwiftCrossUI não tem grades. Esta arruma as células em linhas e colunas.

public struct GridItem: Sendable {
    public enum Size: Sendable {
        case fixed(CGFloat)
        case flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity)
        case adaptive(minimum: CGFloat, maximum: CGFloat = .infinity)
    }

    let size: Size
    let spacing: CGFloat?
    let alignment: Alignment
    public init(_ size: Size = .flexible(), spacing: CGFloat? = nil, alignment: Alignment = .center) {
        (self.size, self.spacing, self.alignment) = (size, spacing, alignment)
    }
}

/// Pela largura das colunas, que se conhece de antemão.
public struct LazyVGrid<Content: View>: View {
    private let columns: [GridItem]
    private let alignment: HorizontalAlignment
    private let spacing: CGFloat
    private let content: Content

    public init(
        columns: [GridItem], alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content
    ) {
        (self.columns, self.alignment, self.spacing, self.content) = (columns, alignment, spacing ?? 8, content())
    }

    public var body: some View {
        CellGrid(plan: .columns(columns), alignment: alignment, columnSpacing: 8, rowSpacing: spacing, rows: [
            CellRow(cells: Piece.list(content).map(Cell.init)),
        ])
    }
}

/// As células descem por cada coluna, e a coluna tem a largura da maior delas.
public struct LazyHGrid<Content: View>: View {
    private let rows: [GridItem]
    private let spacing: CGFloat
    private let content: Content

    public init(rows: [GridItem], spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        (self.rows, self.spacing, self.content) = (rows, spacing ?? 8, content())
    }

    public var body: some View {
        let cells = Piece.list(content).map(Cell.init)
        CellGrid(
            plan: .natural, alignment: .center, columnSpacing: spacing, rowSpacing: rows.first?.spacing ?? 8,
            rows: rows.indices.map { row in
                CellRow(cells: stride(from: row, to: cells.count, by: rows.count).map { cells[$0] }, height: rows[row].fixedSize)
            })
    }
}

extension GridItem {
    fileprivate var fixedSize: CGFloat? { if case .fixed(let size) = size { size } else { nil } }
}

public struct Grid<Content: View>: View {
    private let alignment: Alignment
    private let spacing: (CGFloat, CGFloat)
    private let content: Content

    public init(
        alignment: Alignment = .center, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.alignment = alignment
        spacing = (horizontalSpacing ?? 8, verticalSpacing ?? 8)
        self.content = content()
    }

    public var body: some View {
        CellGrid(
            plan: .natural, alignment: alignment.horizontal, columnSpacing: spacing.0, rowSpacing: spacing.1,
            rows: Piece.list(content).map { piece in
                guard let row = piece.view as? any GridRowContent else {
                    return CellRow(cells: [Cell(piece)], isWide: true)
                }
                return CellRow(cells: row.pieces.map {
                    Cell(Piece(key: [piece.key, $0.key], view: $0.view, changes: piece.changes + $0.changes))
                })
            })
    }
}

@MainActor private protocol GridRowContent { var pieces: [Piece] { get } }

/// Uma linha de um `Grid`.
public struct GridRow<Content: View>: View, GridRowContent {
    private let content: Content
    public init(alignment: VerticalAlignment? = nil, @ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View { HStack { content } }
    fileprivate var pieces: [Piece] { Piece.list(content) }
}

@MainActor private protocol ColumnAligned { var column: HorizontalAlignment { get } }

private struct AlignedCell<Base: View>: View, ColumnAligned {
    let base: Base
    let column: HorizontalAlignment
    var body: some View { base }
}

@MainActor private protocol ColumnSpanning { var span: Int { get } }

private struct SpanningCell<Base: View>: View, ColumnSpanning {
    let base: Base
    let span: Int
    var body: some View { base }
}

extension View {
    /// Quantas colunas a célula ocupa.
    public func gridCellColumns(_ count: Int) -> some View { SpanningCell(base: self, span: max(1, count)) }
    /// Vale para a coluna inteira.
    public func gridColumnAlignment(_ alignment: HorizontalAlignment) -> some View { AlignedCell(base: self, column: alignment) }
    public func gridCellUnsizedAxes(_ axes: Axis.Set) -> some View { self }
}

// MARK: As partes de um conteúdo

@MainActor protocol PieceSource { var pieces: [Piece] { get } }

/// Uma das views escritas dentro de um construtor, com um nome que não muda entre uma atualização e outra.
struct Piece {
    let key: AnyHashable
    let view: any View
    /// O que os modificadores postos na linha inteira de um `Grid` mudam em cada célula, de fora para dentro.
    var changes: [(EnvironmentValues) -> EnvironmentValues] = []

    @MainActor static func list(_ content: any View) -> [Piece] {
        if let source = content as? any PieceSource { return source.pieces }
        // Os tipos com que o SwiftCrossUI embrulha o que o construtor recebe.
        let kind = String(describing: type(of: content))
        let mirror = Mirror(reflecting: content)
        if kind.hasPrefix("TupleView") {
            return mirror.children.enumerated().flatMap { index, child in
                (child.value as? any View).map { nested($0, in: index) } ?? []
            }
        }
        if kind.hasPrefix("EitherView"), let storage = mirror.descendant("storage"),
            let choice = Mirror(reflecting: storage).children.first, let view = choice.value as? any View {
            return nested(view, in: choice.label ?? "")
        }
        if kind.hasPrefix("OptionalView") {
            return (mirror.descendant("view", "some") as? any View).map { nested($0, in: "some") } ?? []
        }
        if kind.hasPrefix("EnvironmentModifier"), let body = mirror.descendant("body") as? any View,
            let change = mirror.descendant("modification") as? (EnvironmentValues) -> EnvironmentValues {
            let inner = list(body)
            if inner.contains(where: { $0.view is any GridRowContent }) {
                return inner.map { Piece(key: $0.key, view: $0.view, changes: [change] + $0.changes) }
            }
        }
        if content is SwiftCrossUI.EmptyView { return [] }
        return [Piece(key: 0, view: content)]
    }

    @MainActor private static func nested(_ view: any View, in place: AnyHashable) -> [Piece] {
        list(view).map { Piece(key: [place, $0.key], view: $0.view, changes: $0.changes) }
    }
}

extension ForEach: PieceSource where Content: View {
    var pieces: [Piece] {
        data.flatMap { element in
            let id = AnyHashable(element[keyPath: id])
            return Piece.list(content(element)).map { Piece(key: [id, $0.key], view: $0.view, changes: $0.changes) }
        }
    }
}

// MARK: A grade

private struct Cell {
    let key: AnyHashable
    let view: AnyView
    let column: HorizontalAlignment?
    let span: Int
    let changes: [(EnvironmentValues) -> EnvironmentValues]

    @MainActor init(_ piece: Piece) {
        changes = piece.changes
        key = piece.key
        view = Self.erase(piece.view)
        column = (piece.view as? any ColumnAligned)?.column
        span = (piece.view as? any ColumnSpanning)?.span ?? 1
    }

    @MainActor private static func erase<V: View>(_ view: V) -> AnyView { AnyView(view) }
}

private struct CellRow {
    var cells: [Cell]
    var height: CGFloat?
    /// Atravessa todas as colunas, como um traço entre as linhas.
    var isWide = false

    /// A coluna em que cada célula começa.
    var starts: [Int] {
        var next = 0
        return cells.map { cell in
            defer { next += cell.span }
            return next
        }
    }
}

private struct CellGrid: View {
    enum Plan {
        /// Cada coluna com a largura da maior célula.
        case natural
        /// Uma linha só, que se quebra nestas colunas.
        case columns([GridItem])
    }

    let plan: Plan
    let alignment: HorizontalAlignment
    let columnSpacing: CGFloat
    let rowSpacing: CGFloat
    let rows: [CellRow]
    private let result = Arrangement()

    init(plan: Plan, alignment: HorizontalAlignment, columnSpacing: CGFloat, rowSpacing: CGFloat, rows: [CellRow]) {
        (self.plan, self.alignment, self.columnSpacing, self.rowSpacing, self.rows) = (plan, alignment, columnSpacing, rowSpacing, rows)
    }

    /// Onde cada célula ficou na última conta.
    final class Arrangement {
        var origins: [(key: AnyHashable, origin: CGPoint)] = []
    }

    final class Nodes: ViewGraphNodeChildren {
        var nodes: [AnyHashable: AnyViewGraphNode<AnyView>] = [:]
        /// As que estão na tela, na ordem.
        var shown: [AnyHashable] = []
        var widgets: [AnyWidget] { shown.compactMap { nodes[$0]?.widget } }
        var erasedNodes: [ErasedViewGraphNode] { shown.compactMap { nodes[$0].map(ErasedViewGraphNode.init(wrapping:)) } }
    }

    let body = SwiftCrossUI.EmptyView()

    func children<B: BaseAppBackend>(
        backend: B, snapshots: [ViewGraphSnapshotter.NodeSnapshot]?, environment: EnvironmentValues
    ) -> any ViewGraphNodeChildren { Nodes() }

    func layoutableChildren<B: BaseAppBackend>(
        backend: B, children: any ViewGraphNodeChildren
    ) -> [LayoutSystem.LayoutableChild] { [] }

    func asWidget<B: BaseAppBackend>(_ children: any ViewGraphNodeChildren, backend: B) -> B.Widget { backend.createContainer() }

    func computeLayout<B: BaseAppBackend>(
        _ widget: B.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: B
    ) -> ViewLayoutResult {
        let nodes = children as! Nodes
        let environment = environment.with(\.layoutAlignment, .center)
        var last: [AnyHashable: ViewLayoutResult] = [:]
        func measure(_ cell: Cell, _ width: CGFloat?, _ height: CGFloat? = nil, isFinal: Bool = false) -> ViewSize {
            // Só a última medida vale; as outras são sondagens, que cada célula guarda e não refaz.
            let environment = isFinal ? environment : environment.with(\.allowLayoutCaching, true)
            let own = cell.changes.reduce(environment) { $1($0) }
            let node = nodes.nodes[cell.key] ?? AnyViewGraphNode(for: cell.view, backend: backend, environment: own)
            nodes.nodes[cell.key] = node
            let layout = node.computeLayout(
                with: cell.view, proposedSize: ProposedViewSize(width.map { Double($0) }, height.map { Double($0) }),
                environment: own)
            last[cell.key] = layout
            return layout.size
        }

        var lines = rows
        var widths: [CGFloat] = []
        var gaps: [CGFloat] = []
        /// O espaço de uma célula: as colunas dela e os vãos entre elas.
        func room(_ column: Int, _ span: Int) -> CGFloat {
            widths[column..<column + span].reduce(0, +) + gaps[column..<column + span - 1].reduce(0, +)
        }
        var alignments: [HorizontalAlignment] = []
        var verticals: [VerticalAlignment] = []
        switch plan {
        case .columns(let items):
            let columns = Self.widths(items, spacing: columnSpacing, in: proposedSize.width.map { CGFloat($0) })
            widths = columns.map(\.width)
            gaps = columns.map(\.gap)
            alignments = columns.map(\.alignment.horizontal)
            verticals = columns.map(\.alignment.vertical)
            let cells = rows.flatMap(\.cells)
            lines = stride(from: 0, to: cells.count, by: max(1, widths.count)).map {
                CellRow(cells: Array(cells[$0..<min($0 + widths.count, cells.count)]))
            }
        case .natural:
            let count = lines.filter { !$0.isWide }.map { $0.cells.reduce(0) { $0 + $1.span } }.max() ?? 0
            widths = Array(repeating: 0, count: count)
            alignments = Array(repeating: alignment, count: count)
            for line in lines where !line.isWide {
                for (column, cell) in zip(line.starts, line.cells) where cell.span == 1 {
                    widths[column] = max(widths[column], measure(cell, nil, line.height).width)
                    if let own = cell.column { alignments[column] = own }
                }
            }
            gaps = Array(repeating: columnSpacing, count: count)
            verticals = Array(repeating: .center, count: count)
            // Uma célula de várias colunas só alarga a última delas, e só o que faltar.
            for line in lines where !line.isWide {
                for (column, cell) in zip(line.starts, line.cells) where cell.span > 1 {
                    let missing = CGFloat(measure(cell, nil, line.height).width) - room(column, cell.span)
                    if missing > 0 { widths[column + cell.span - 1] += missing }
                }
            }
        }

        let columns = widths.reduce(0, +) + gaps.dropLast().reduce(0, +)
        // Uma frase entre as linhas pode ser mais larga que as colunas; a grade cresce com ela, até onde há espaço.
        let phrases = lines.filter(\.isWide).flatMap(\.cells).map { CGFloat(measure($0, nil).width) }.max() ?? 0
        let total = max(columns, min(phrases, proposedSize.width.map { CGFloat($0) } ?? phrases))
        var y: CGFloat = 0
        var origins: [(AnyHashable, CGPoint)] = []
        for (index, line) in lines.enumerated() {
            if index > 0 { y += rowSpacing }
            let starts = line.starts
            var sizes = zip(starts, line.cells).map { column, cell in
                measure(cell, line.isWide ? total : room(column, cell.span), line.height, isFinal: true)
            }
            let height = line.height ?? sizes.map(\.height).max() ?? 0
            // Cartões da mesma linha ficam da mesma altura, se o conteúdo deles sabe crescer. No Mac as letras são mais baixas, e
            // a altura mínima de cada um já basta.
            if case .columns = plan, line.height == nil {
                for (index, cell) in line.cells.enumerated() where sizes[index].height < Double(height) - 0.5 {
                    sizes[index] = measure(cell, room(starts[index], cell.span), height, isFinal: true)
                }
            }
            var x = line.isWide ? 0 : alignment.offset(columns, in: total)
            for (index, cell) in line.cells.enumerated() {
                let column = starts[index]
                let width = line.isWide ? total : room(column, cell.span)
                let across = line.isWide ? alignment : alignments[column]
                let down = line.isWide ? VerticalAlignment.center : verticals[column]
                origins.append((cell.key, CGPoint(
                    x: x + across.offset(sizes[index].width, in: width), y: y + down.offset(sizes[index].height, in: height))))
                x += width + (line.isWide ? 0 : gaps[column + cell.span - 1])
            }
            y += height
        }
        result.origins = origins
        return ViewLayoutResult(size: ViewSize(total, y), childResults: origins.compactMap { last[$0.0] })
    }

    func commit<B: BaseAppBackend>(
        _ widget: B.Widget, children: any ViewGraphNodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: B
    ) {
        let nodes = children as! Nodes
        let keys = result.origins.map(\.key)
        if keys != nodes.shown {
            backend.removeAllChildren(of: widget)
            for (index, key) in keys.enumerated() { backend.insert(nodes.nodes[key]!.widget.into(), into: widget, at: index) }
            nodes.shown = keys
            let kept = Set(keys)
            nodes.nodes = nodes.nodes.filter { kept.contains($0.key) }
        }
        for (index, item) in result.origins.enumerated() {
            _ = nodes.nodes[item.key]?.commit()
            backend.setPosition(ofChildAt: index, in: widget, to: SIMD2(whole(item.origin.x), whole(item.origin.y)))
        }
        backend.setSize(of: widget, to: SIMD2(whole(layout.size.width), whole(layout.size.height)))
    }

    /// As larguras das colunas, repartindo o que sobra entre as que esticam.
    private static func widths(
        _ items: [GridItem], spacing: CGFloat, in space: CGFloat?
    ) -> [(width: CGFloat, gap: CGFloat, alignment: Alignment)] {
        var columns: [(range: ClosedRange<CGFloat>, gap: CGFloat, alignment: Alignment)] = []
        for item in items {
            let gap = item.spacing ?? spacing
            switch item.size {
            case .fixed(let width): columns.append((width...width, gap, item.alignment))
            case .flexible(let least, let most): columns.append((least...max(least, most), gap, item.alignment))
            case .adaptive(let least, let most):
                let count = max(1, Int((((space ?? least) + gap) / (least + gap)).rounded(.down)))
                columns += Array(repeating: (least...max(least, most), gap, item.alignment), count: count)
            }
        }
        guard let space, space.isFinite else { return columns.map { ($0.range.lowerBound, $0.gap, $0.alignment) } }
        var left = space - columns.dropLast().reduce(0) { $0 + $1.gap }
        var widths = [CGFloat](repeating: 0, count: columns.count)
        // Primeiro as que esticam menos; o que elas não usam fica para as outras.
        let order = columns.indices.sorted {
            columns[$0].range.upperBound - columns[$0].range.lowerBound < columns[$1].range.upperBound - columns[$1].range.lowerBound
        }
        for (done, index) in order.enumerated() {
            let share = left / CGFloat(columns.count - done)
            widths[index] = min(columns[index].range.upperBound, max(columns[index].range.lowerBound, share)).rounded(.down)
            left -= widths[index]
        }
        return columns.indices.map { (widths[$0], columns[$0].gap, columns[$0].alignment) }
    }
}

extension HorizontalAlignment {
    fileprivate func offset(_ size: CGFloat, in space: CGFloat) -> CGFloat {
        self == .leading ? 0 : self == .trailing ? space - size : (space - size) / 2
    }
}

extension VerticalAlignment {
    fileprivate func offset(_ size: CGFloat, in space: CGFloat) -> CGFloat {
        self == .top ? 0 : self == .bottom ? space - size : (space - size) / 2
    }
}

// MARK: O que couber

/// Mostra a primeira das views que cabe no espaço, ou a última.
public struct ViewThatFits<Content: View>: View {
    private let axes: Axis.Set
    public let body: Content
    private let choice = Choice()

    private final class Choice { var index = 0 }

    public init(in axes: Axis.Set = [.horizontal, .vertical], @ViewBuilder content: () -> Content) {
        (self.axes, body) = (axes, content())
    }

    public func layoutableChildren<B: BaseAppBackend>(
        backend: B, children: any ViewGraphNodeChildren
    ) -> [LayoutSystem.LayoutableChild] { [] }

    public func children<B: BaseAppBackend>(
        backend: B, snapshots: [ViewGraphSnapshotter.NodeSnapshot]?, environment: EnvironmentValues
    ) -> any ViewGraphNodeChildren { body.children(backend: backend, snapshots: snapshots, environment: environment) }

    public func asWidget<B: BaseAppBackend>(_ children: any ViewGraphNodeChildren, backend: B) -> B.Widget {
        let container = backend.createContainer()
        for (index, widget) in children.widgets.enumerated() { backend.insert(widget.into(), into: container, at: index) }
        return container
    }

    public func computeLayout<B: BaseAppBackend>(
        _ widget: B.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: B
    ) -> ViewLayoutResult {
        let options = body.layoutableChildren(backend: backend, children: children)
        for (index, option) in options.enumerated() {
            choice.index = index
            guard index < options.count - 1 else { break }
            let ideal = option.computeLayout(
                proposedSize: ProposedViewSize(
                    axes.contains(.horizontal) ? nil : proposedSize.width, axes.contains(.vertical) ? nil : proposedSize.height),
                environment: environment.with(\.allowLayoutCaching, true)).size
            if !axes.contains(.horizontal) || ideal.width <= (proposedSize.width ?? .infinity) + 0.5,
                !axes.contains(.vertical) || ideal.height <= (proposedSize.height ?? .infinity) + 0.5 { break }
        }
        guard options.indices.contains(choice.index) else { return ViewLayoutResult(size: .zero, childResults: []) }
        let layout = options[choice.index].computeLayout(proposedSize: proposedSize, environment: environment)
        return ViewLayoutResult(size: layout.size, childResults: [layout])
    }

    public func commit<B: BaseAppBackend>(
        _ widget: B.Widget, children: any ViewGraphNodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: B
    ) {
        let options = body.layoutableChildren(backend: backend, children: children)
        for (index, option) in options.enumerated() {
            if index == choice.index { _ = option.commit() }
            // As outras continuam montadas, longe da vista.
            backend.setPosition(ofChildAt: index, in: widget, to: index == choice.index ? .zero : SIMD2(-20000, -20000))
        }
        backend.setSize(of: widget, to: SIMD2(whole(layout.size.width), whole(layout.size.height)))
    }
}
