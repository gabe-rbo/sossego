import SwiftCrossUI
#if os(macOS)
import AppKit
import AppKitBackend
#elseif os(Windows)
import WinUI
import WinUIBackend
#endif

extension View {
    /// Procura a lista rolável de dentro desta view e a liga ao `proxy`.
    func findsScroller(for proxy: ScrollViewProxy) -> some View {
        #if os(macOS)
        inspect { (root: AppKit.NSView) in
            proxy.scrollToEnd = { [weak root] in
                DispatchQueue.main.async {
                    guard let root, let scroller = scroller(in: root), let document = scroller.documentView else { return }
                    document.scroll(NSPoint(x: 0, y: document.isFlipped ? document.bounds.height : 0))
                }
            }
        }
        #elseif os(Windows)
        inspect { (root: WinUI.FrameworkElement) in
            proxy.scrollToEnd = { [weak root] in
                guard let root else { return }
                // O tamanho novo só existe depois que a lista se arruma.
                _ = try? root.dispatcherQueue.tryEnqueue(.low) {
                    guard let scroller = scroller(in: root) else { return }
                    _ = try? scroller.changeView(nil, scroller.scrollableHeight, nil)
                }
            }
        }
        #endif
    }
}

#if os(macOS)
@MainActor private func scroller(in view: AppKit.NSView) -> NSScrollView? {
    (view as? NSScrollView) ?? view.subviews.lazy.compactMap { scroller(in: $0) }.first
}
#elseif os(Windows)
@MainActor private func scroller(in element: DependencyObject) -> ScrollViewer? {
    if let found = element as? ScrollViewer { return found }
    let count = VisualTreeHelper.getChildrenCount(element)
    for index in 0..<count {
        if let child = VisualTreeHelper.getChild(element, index), let found = scroller(in: child) { return found }
    }
    return nil
}
#endif
