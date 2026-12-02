import AppKit
import SwiftUI

struct DeckInput: ViewModifier {
    @Environment(AppModel.self) private var model
    @State private var keyMonitor: Any?
    @State private var scrollMonitor: Any?
    @State private var scrollTotal: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .onAppear(perform: install)
            .onDisappear(perform: remove)
    }

    private func install() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handleKey(event) ? nil : event
        }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            handleScroll(event) ? nil : event
        }
    }

    private func remove() {
        [keyMonitor, scrollMonitor].compactMap { $0 }.forEach(NSEvent.removeMonitor)
        keyMonitor = nil
        scrollMonitor = nil
    }

    private var blocked: Bool {
        model.blocksDeckKeys || NSApp.keyWindow?.firstResponder is NSText || NSApp.keyWindow?.attachedSheet != nil
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        guard !blocked, event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
              let command = DeckCommand(keyCode: event.keyCode, characters: event.charactersIgnoringModifiers ?? "")
        else { return false }
        return model.run(command)
    }

    private func handleScroll(_ event: NSEvent) -> Bool {
        guard !blocked, event.hasPreciseScrollingDeltas, model.deck.current != nil else { return false }
        if event.phase == .began { scrollTotal = 0 }
        guard abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) || scrollTotal != 0 else { return false }
        scrollTotal += event.scrollingDeltaX
        model.deck.swipeOffset = scrollTotal
        if event.phase == .ended || event.phase == .cancelled {
            let distance = scrollTotal
            scrollTotal = 0
            model.deck.finishSwipe(distance)
        }
        return true
    }
}
