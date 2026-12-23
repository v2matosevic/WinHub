import SwiftUI

/// The notch's main view: recent captures, with a compact player beside them
/// while something is playing.
struct HomeView: View {
    @ObservedObject var media: MediaWatcher
    @ObservedObject var captures: CaptureStore
    var accent: Color
    var onOpen: (CaptureStore.Item) -> Void
    var onShowAll: () -> Void

    var body: some View {
        HStack(spacing: NotchStyle.gap) {
            if media.now.title != nil {
                CompactPlayer(media: media, accent: accent)
                    .frame(width: 220)
            }
            strip
        }
        .padding(.top, 2)
    }

    @ViewBuilder private var strip: some View {
        if captures.items.isEmpty {
            Text("Your screenshots and recordings appear here")
                .font(.system(size: 12))
                .foregroundStyle(NotchStyle.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(captures.items) { item in
                        CaptureThumb(item: item, captures: captures) { onOpen(item) }
                    }
                    Button(action: onShowAll) {
                        Text("Show All")
                            .font(.system(size: 12, weight: .medium))
                            .frame(width: 84)
                            .frame(maxHeight: .infinity)
                            .background(RoundedRectangle(cornerRadius: 10).fill(NotchStyle.tileFill))
                    }
                    .buttonStyle(GlyphButtonStyle())
                }
                .frame(height: 104)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// Click to edit, drag into any app, hover for Copy.
private struct CaptureThumb: View {
    let item: CaptureStore.Item
    let captures: CaptureStore
    var onOpen: () -> Void

    @State private var image: NSImage?
    @State private var hovering = false
    @State private var copied = false

    var body: some View {
        Button(action: onOpen) {
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(NotchStyle.tileFill)
                if let image {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                }
                if item.isRecording {
                    Image(systemName: "play.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(.black.opacity(0.6)))
                }
            }
            .frame(width: 138, height: 104)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(Color.white.opacity(hovering ? 0.5 : 0.12)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            Button {
                captures.copy(item)
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 7).fill(.black.opacity(0.7)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Copy")
            .padding(5)
            .opacity(hovering ? 1 : 0)
        }
        .onHover { hovering = $0 }
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .help(item.isRecording ? "Click to trim, drag to use" : "Click to edit, drag to use")
        .task(id: item.id) {
            image = await ThumbnailLoader.shared.thumbnail(for: item.url, side: 208, key: item.id)
        }
    }
}

/// Artwork, title, scrubber and transport in the width of two captures.
private struct CompactPlayer: View {
    @ObservedObject var media: MediaWatcher
    var accent: Color

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 10) {
                Group {
                    if let art = media.artwork {
                        Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        Image(systemName: "music.note")
                            .foregroundStyle(NotchStyle.tertiaryText)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(NotchStyle.tileFill)
                    }
                }
                .frame(width: 42, height: 42)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 1) {
                    Text(media.now.title ?? "")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(NotchStyle.primaryText)
                    Text(media.now.artist ?? "")
                        .font(.system(size: 12))
                        .foregroundStyle(NotchStyle.secondaryText)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            ScrubberView(media: media, accent: accent)
            HStack(spacing: 10) {
                control("backward.fill", 12, "Previous") { media.send(.previousTrack) }
                control(media.now.playing ? "pause.fill" : "play.fill", 17, media.now.playing ? "Pause" : "Play") { media.send(.togglePlayPause) }
                control("forward.fill", 12, "Next") { media.send(.nextTrack) }
            }
            .disabled(!media.isAvailable)
        }
    }

    private func control(_ symbol: String, _ size: CGFloat, _ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .bold))
                .foregroundStyle(NotchStyle.primaryText)
        }
        .buttonStyle(TransportButtonStyle(diameter: 28))
        .accessibilityLabel(name)
    }
}
