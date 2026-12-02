import Foundation
import Observation
import SwiftUI

struct Banner: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let isError: Bool
}

enum Verdict {
    case trash, keep, favourite

    var color: Color {
        switch self {
        case .trash: .red
        case .keep: .green
        case .favourite: .yellow
        }
    }

    var icon: String {
        switch self {
        case .trash: "trash.fill"
        case .keep: "checkmark"
        case .favourite: "star.fill"
        }
    }

    var label: String {
        switch self {
        case .trash: "Trashed"
        case .keep: "Kept"
        case .favourite: "Favourite"
        }
    }
}

struct Stamp: Identifiable, Equatable {
    let id = UUID()
    let verdict: Verdict
}

struct Confirmation: Identifiable {
    let id = UUID()
    let title: String
    let lines: [String]
    let actionLabel: String
    var footer = "You can undo this with ⌘Z or from History."
    let action: () -> Void
}

@MainActor
@Observable
final class Feedback {
    var banner: Banner?
    var stamp: Stamp?
    var confirmation: Confirmation?

    func show(_ text: String, error: Bool = false) {
        let next = Banner(text: text, isError: error)
        banner = next
        Task {
            try? await Task.sleep(for: .seconds(error ? 8 : 4))
            if banner == next { banner = nil }
        }
    }

    func stamp(_ verdict: Verdict) {
        let next = Stamp(verdict: verdict)
        stamp = next
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            if stamp == next { stamp = nil }
        }
    }
}
