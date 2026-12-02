import CratekeeperCore
import SwiftUI

struct DeckView: View {
    @Environment(AppModel.self) private var model
    @Environment(DeckModel.self) private var deck
    @Environment(LibraryModel.self) private var library
    @Environment(Feedback.self) private var feedback

    var body: some View {
        VStack(spacing: 16) {
            header
            if let item = deck.current {
                Group {
                    switch item {
                    case .track(let card): TrackCardView(card: card)
                    case .folder(let folder): FolderCardView(folder: folder)
                    }
                }
                .id(item.id)
                .offset(x: deck.swipeOffset)
                .rotationEffect(.degrees(Double(deck.swipeOffset) / 40))
                .overlay(alignment: .top) { swipeHint }
                .gesture(
                    DragGesture(minimumDistance: 12)
                        .onChanged { deck.swipeOffset = $0.translation.width }
                        .onEnded { deck.finishSwipe($0.translation.width) }
                )
                .animation(.spring(duration: 0.25), value: deck.swipeOffset)
            } else if library.loading == nil {
                ContentUnavailableView("Deck is empty", systemImage: "checkmark.circle", description: Text("Every track is kept, favourited or gone. Kept tracks come back after \(LibraryActions.keepMonths) months."))
            }
            Spacer(minLength: 0)
            shortcutStrip
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .overlay { StampView(stamp: feedback.stamp) }
        .animation(.spring(duration: 0.3, bounce: 0.4), value: feedback.stamp)
        .onChange(of: deck.current?.id, initial: true) { deck.cardChanged() }
        .modifier(DeckInput())
    }

    private var header: some View {
        HStack {
            Picker("Order", selection: Bindable(deck).mode) {
                ForEach(RankMode.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Spacer()
            if let loading = library.loading {
                ProgressView().controlSize(.small)
                Text(loading).foregroundStyle(.secondary)
            } else {
                Text("\(deck.items.count) cards left").foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }

    @ViewBuilder
    private var swipeHint: some View {
        if deck.swipeOffset < -40 {
            SwipeHint(label: "Trash", icon: "trash", color: .red)
        } else if deck.swipeOffset > 40 {
            SwipeHint(label: "Keep", icon: "checkmark", color: .green)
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
}

private struct SwipeHint: View {
    let label: String
    let icon: String
    let color: Color

    var body: some View {
        Label(label, systemImage: icon)
            .font(.headline)
            .padding(8)
            .background(color.opacity(0.85), in: Capsule())
            .foregroundStyle(.white)
            .padding(.top, -14)
    }
}

struct StampView: View {
    let stamp: Stamp?

    var body: some View {
        if let stamp {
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
}
