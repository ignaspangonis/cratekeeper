enum DeckCommand: Equatable {
    case trash, keep, skip, togglePlay, seekBack, seekForward, favourite, cloneToFolder, expandFolder, showLegend
    case sendToPinned(Int)

    init?(keyCode: UInt16, characters: String) {
        switch (keyCode, characters.lowercased()) {
        case (_, "?"): self = .showLegend
        case (_, "d"): self = .trash
        case (_, "k"): self = .keep
        case (_, "s"), (125, _): self = .skip
        case (_, " "): self = .togglePlay
        case (123, _): self = .seekBack
        case (124, _): self = .seekForward
        case (_, "f"): self = .favourite
        case (_, "/"): self = .cloneToFolder
        case (_, "t"), (36, _): self = .expandFolder
        case (_, let key) where key.count == 1 && ("1"..."9").contains(key): self = .sendToPinned(Int(key)!)
        default: return nil
        }
    }
}
