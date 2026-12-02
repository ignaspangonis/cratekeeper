import AppKit
import CratekeeperCore
import SwiftUI

struct DeckView: View {
    @Environment(AppModel.self) private var model
    @State private var keyMonitor: Any?
    @State private var scrollMonitor: Any?
    @State private var scrollTotal: CGFloat = 0

    var body: some View {
        VStack(spacing: 16) {
            header
            if let item = model.current {
                Group {
                    switch item {
                    case .track(let card): TrackCardView(card: card)
                    case .folder(let folder): FolderCardView(folder: folder)
                    }
                }
                .id(item.id)
                .offset(x: model.swipeOffset)
                .rotationEffect(.degrees(Double(model.swipeOffset) / 40))
                .overlay(alignment: .top) { swipeHint }
                .gesture(dragGesture(item))
                .animation(.spring(duration: 0.25), value: model.swipeOffset)
            } else if model.loading == nil {
                ContentUnavailableView("Deck is empty", systemImage: "checkmark.circle", description: Text("Every track is kept, favourited or gone. Kept tracks come back after \(LibraryActions.keepMonths) months."))
            }
            Spacer(minLength: 0)
            shortcutStrip
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay { stampView }
        .animation(.spring(duration: 0.3, bounce: 0.4), value: model.stamp)
        .onAppear(perform: installMonitors)
        .onDisappear(perform: removeMonitors)
    }

    private var header: some View {
        HStack {
            Picker("Order", selection: Bindable(model).mode) {
                ForEach(RankMode.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Spacer()
            if let loading = model.loading {
                ProgressView().controlSize(.small)
                Text(loading).foregroundStyle(.secondary)
            } else {
                Text("\(model.deck.count) cards left").foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }

    @ViewBuilder
    private var stampView: some View {
        if let stamp = model.stamp {
            ZStack {
                stamp.verdict.color.opacity(0.15)
                VStack(spacing: 10) {
                    Image(systemName: stamp.verdict.icon)
                        .font(.system(size: 56, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 120, height: 120)
                        .background(stamp.verdict.color, in: Circle())
                        .shadow(color: stamp.verdict.color.opacity(0.5), radius: 16)
                    Text(stamp.verdict.label)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .background(stamp.verdict.color, in: Capsule())
                }
            }
            .id(stamp.id)
            .transition(.scale(scale: 0.6).combined(with: .opacity))
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var swipeHint: some View {
        if model.swipeOffset < -40 {
            Label("Trash", systemImage: "trash").font(.headline).padding(8).background(.red.opacity(0.85), in: Capsule()).foregroundStyle(.white).padding(.top, -14)
        } else if model.swipeOffset > 40 {
            Label("Keep", systemImage: "checkmark").font(.headline).padding(8).background(.green.opacity(0.85), in: Capsule()).foregroundStyle(.white).padding(.top, -14)
        }
    }

    private var shortcutStrip: some View {
        HStack(spacing: 14) {
            ForEach(Shortcut.strip, id: \.key) { shortcut in
                HStack(spacing: 4) {
                    KeyCap(shortcut.key)
                    Text(shortcut.label).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button { model.showLegend = true } label: { Label("All shortcuts", systemImage: "keyboard") }
                .buttonStyle(.link)
        }
    }

    private func dragGesture(_ item: DeckItem) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { model.swipeOffset = $0.translation.width }
            .onEnded { value in finishSwipe(value.translation.width, item: item) }
    }

    private func finishSwipe(_ distance: CGFloat, item: DeckItem) {
        let threshold: CGFloat = 140
        model.swipeOffset = 0
        if distance <= -threshold { trash(item) } else if distance >= threshold { keep(item) }
    }

    private func trash(_ item: DeckItem) {
        switch item {
        case .track(let card): model.requestTrash(card)
        case .folder(let folder): model.requestTrashFolder(folder)
        }
    }

    private func keep(_ item: DeckItem) {
        switch item {
        case .track(let card): model.keep(card)
        case .folder(let folder): model.keepFolder(folder)
        }
    }

    private func installMonitors() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            handle(event) ? nil : event
        }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            handleScroll(event) ? nil : event
        }
    }

    private func removeMonitors() {
        [keyMonitor, scrollMonitor].compactMap { $0 }.forEach(NSEvent.removeMonitor)
        keyMonitor = nil
        scrollMonitor = nil
    }

    private var blocked: Bool {
        model.selection != .deck || model.confirmation != nil || model.showFolderSearch || model.showLegend
            || NSApp.keyWindow?.firstResponder is NSText || NSApp.keyWindow?.attachedSheet != nil
    }

    private func handleScroll(_ event: NSEvent) -> Bool {
        guard !blocked, event.hasPreciseScrollingDeltas, let item = model.current else { return false }
        if event.phase == .began { scrollTotal = 0 }
        guard abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) || scrollTotal != 0 else { return false }
        scrollTotal += event.scrollingDeltaX
        model.swipeOffset = scrollTotal
        if event.phase == .ended || event.phase == .cancelled {
            let distance = scrollTotal
            scrollTotal = 0
            finishSwipe(distance, item: item)
        }
        return true
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard !blocked else { return false }
        let modifiers = event.modifierFlags.intersection([.command, .control, .option])
        guard modifiers.isEmpty else { return false }
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if key == "?" { model.showLegend = true; return true }
        guard let item = model.current else { return false }
        switch (event.keyCode, key) {
        case (_, "d"): trash(item)
        case (_, "k"): keep(item)
        case (_, "s"), (125, _): model.skip()
        case (_, " "):
            guard let card = model.currentTrack, let url = model.url(card.primary.path) else { return false }
            model.player.toggle(url)
        case (123, _): model.player.jump(-PreviewPlayer.jumpSeconds)
        case (124, _): model.player.jump(PreviewPlayer.jumpSeconds)
        case (_, "f"):
            guard let card = model.currentTrack else { return false }
            model.favourite(card)
        case (_, "/"):
            guard model.currentTrack != nil else { return false }
            model.showFolderSearch = true
        case (_, "t"), (36, _):
            guard case .folder(let folder) = item else { return false }
            model.expandFolder(folder)
        case (_, let digit) where digit.count == 1 && ("1"..."9").contains(digit):
            model.sendToPinned(Int(digit)!)
        default:
            return false
        }
        return true
    }
}

struct TrackCardView: View {
    @Environment(AppModel.self) private var model
    let card: TrackCard

    var body: some View {
        let tags = model.tags[card.primary.path]
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(tags.map { $0.title.isEmpty ? card.primary.name : $0.title } ?? card.primary.name)
                        .font(.title2.weight(.semibold))
                        .lineLimit(2)
                    Text(tags.map { $0.artist.isEmpty ? "Unknown artist" : $0.artist } ?? " ")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    if tags?.fromFilename == true {
                        Text("No tags; read from the filename").font(.caption).foregroundStyle(.tertiary)
                    }
                }
                Spacer()
                RekordboxBadge(card: card)
            }
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                GridRow {
                    Fact("Size", Format.bytes(card.totalSize) + (card.files.count > 1 ? " (all copies)" : ""))
                    Fact("Created", Format.date(card.oldest))
                }
                GridRow {
                    Fact("Format", [card.primary.fileExtension.uppercased(), tags.flatMap { Format.kbps(size: card.primary.size, duration: $0.duration) }].compactMap { $0 }.joined(separator: " · "))
                    Fact("Copies", "\(card.files.count)")
                }
                GridRow {
                    Fact("Length", tags.map { Duration.seconds($0.duration).formatted(.time(pattern: .minuteSecond)) } ?? "…")
                    Fact("rekordbox", card.plays > 0 ? "played \(card.plays)×" : card.inRekordbox ? "imported, never played" : "not imported")
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(card.files.count == 1 ? "Folder" : "Folders (click one to trash only that copy)")
                    .font(.caption).foregroundStyle(.secondary)
                FlowLayout(spacing: 6) {
                    ForEach(card.files, id: \.path) { file in
                        Button { model.requestTrashCopy(card, file: file) } label: {
                            Label(file.folder.isEmpty ? "(library root)" : file.folder, systemImage: "folder")
                                .lineLimit(1)
                        }
                        .buttonStyle(.bordered)
                        .help("Move only \(file.path) to the Trash")
                    }
                }
            }
            PlayerBar(card: card)
            HStack {
                Group {
                    Button(role: .destructive) { model.requestTrash(card) } label: { Label("Trash", systemImage: "trash") }
                    Button { model.keep(card) } label: { Label("Keep 24 months", systemImage: "checkmark") }
                    Button { model.favourite(card) } label: { Label("Favourite", systemImage: "star") }
                    Button { model.showFolderSearch = true } label: { Label("Clone to folder…", systemImage: "plus.square.on.square") }
                }
                .disabled(model.readOnly)
                Spacer()
                Button { model.skip() } label: { Label("Skip", systemImage: "forward") }
            }
            .controlSize(.large)
        }
        .padding(22)
        .frame(maxWidth: 760, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.separator))
        .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
    }
}

struct RekordboxBadge: View {
    let card: TrackCard

    var body: some View {
        if card.inRekordbox {
            Text(card.plays > 0 ? "in rekordbox · played \(card.plays)×" : "in rekordbox")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(card.plays > 0 ? Color.orange.opacity(0.25) : Color.blue.opacity(0.18), in: Capsule())
        }
    }
}

struct PlayerBar: View {
    @Environment(AppModel.self) private var model
    let card: TrackCard

    var body: some View {
        let player = model.player
        let active = player.url == model.url(card.primary.path)
        HStack(spacing: 10) {
            Button {
                if let url = model.url(card.primary.path) { player.toggle(url) }
            } label: {
                Image(systemName: active && player.isPlaying ? "pause.fill" : "play.fill").frame(width: 18)
            }
            .buttonStyle(.borderless)
            .help("Play from 30% (space)")
            Text(active ? time(player.position) : "--:--").monospacedDigit().font(.caption)
            ProgressView(value: active && player.duration > 0 ? min(player.position / player.duration, 1) : 0)
            Text(active && player.duration > 0 ? time(player.duration) : "--:--").monospacedDigit().font(.caption)
        }
    }

    private func time(_ seconds: Double) -> String {
        Duration.seconds(seconds.isFinite ? seconds : 0).formatted(.time(pattern: .minuteSecond))
    }
}

struct FolderCardView: View {
    @Environment(AppModel.self) private var model
    let folder: FolderCard

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Whole folder", systemImage: "folder.fill").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(folder.path).font(.title2.weight(.semibold))
            Text("\(folder.tracks.count) tracks · \(Format.bytes(folder.totalSize)) · \(years) · no plays in rekordbox · \(folder.topHits) of them rank in the top 10%")
                .foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(folder.tracks.prefix(200)) { track in
                        HStack {
                            Text(track.primary.path.dropFirst(folder.path.count + 1)).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(Format.bytes(track.totalSize)).foregroundStyle(.secondary).monospacedDigit()
                        }
                        .font(.callout)
                    }
                }
            }
            .frame(maxHeight: 260)
            HStack {
                Button(role: .destructive) { model.requestTrashFolder(folder) } label: { Label("Trash folder", systemImage: "trash") }
                    .disabled(model.readOnly)
                Button { model.keepFolder(folder) } label: { Label("Keep folder", systemImage: "checkmark") }
                    .disabled(model.readOnly)
                Button { model.expandFolder(folder) } label: { Label("Go track by track", systemImage: "list.bullet") }
                Spacer()
                Button { model.skip() } label: { Label("Skip", systemImage: "forward") }
            }
            .controlSize(.large)
        }
        .padding(22)
        .frame(maxWidth: 760, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.separator))
        .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
    }

    private var years: String {
        guard let range = folder.years else { return "" }
        return range.lowerBound == range.upperBound ? "\(range.lowerBound)" : "\(range.lowerBound)–\(range.upperBound)"
    }
}

struct Fact: View {
    let label: String
    let value: String

    init(_ label: String, _ value: String) {
        self.label = label
        self.value = value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).monospacedDigit()
        }
    }
}

struct KeyCap: View {
    let key: String
    init(_ key: String) { self.key = key }

    var body: some View {
        Text(key)
            .font(.caption.monospaced().weight(.semibold))
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(width: bounds.width, subviews: subviews)
        for (index, origin) in rows.origins.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: ProposedViewSize(rows.sizes[index]))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (origins: [CGPoint], sizes: [CGSize], width: CGFloat, height: CGFloat) {
        var origins: [CGPoint] = []
        var sizes: [CGSize] = []
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxWidth: CGFloat = 0
        for subview in subviews {
            var size = subview.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            origins.append(CGPoint(x: x, y: y))
            sizes.append(size)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxWidth = max(maxWidth, x - spacing)
        }
        return (origins, sizes, maxWidth, y + rowHeight)
    }
}
