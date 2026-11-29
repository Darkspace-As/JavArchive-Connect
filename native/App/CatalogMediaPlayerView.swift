import SwiftUI
import AVKit
import ArchiveCore

/// Created only after OnlineCatalogRepository has verified playback capability,
/// network/display permission, dedicated media permission and response identity.
@MainActor
struct CatalogMediaPlayerView: View {
    private let player: AVPlayer

    init(asset: CatalogPlaybackAsset) {
        self.player = AVPlayer(url: asset.url)
    }

    var body: some View {
        VideoPlayer(player: player)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .onDisappear { player.pause() }
    }
}
