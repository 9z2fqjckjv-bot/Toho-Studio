import Foundation
import SwiftUI
import AppKit
import AVFoundation
import AVKit

public struct SlideVideoPlayerView: NSViewRepresentable {
    public let videoPath: String

    public init(videoPath: String) {
        self.videoPath = videoPath
    }

    public class Coordinator: NSObject {
        var currentVideoPath: String = ""
        var player: AVPlayer?
        var endObserver: Any?
        weak var playerView: AVPlayerView?

        func setupPlayer(with path: String, in view: AVPlayerView) {
            guard currentVideoPath != path || player == nil else { return }
            currentVideoPath = path
            self.playerView = view

            cleanup()

            let url = URL(fileURLWithPath: path)
            let asset = AVURLAsset(url: url)
            let item = AVPlayerItem(asset: asset)
            let newPlayer = AVPlayer(playerItem: item)
            newPlayer.actionAtItemEnd = .none
            newPlayer.automaticallyWaitsToMinimizeStalling = false

            view.wantsLayer = true
            view.layer?.backgroundColor = NSColor.black.cgColor
            view.videoGravity = .resizeAspect
            view.controlsStyle = .inline
            view.showsFullScreenToggleButton = true
            view.player = newPlayer
            self.player = newPlayer

            // ループ再生
            endObserver = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime,
                object: item,
                queue: .main
            ) { [weak newPlayer] _ in
                newPlayer?.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
                newPlayer?.play()
            }

            // 即座に先頭から再生開始
            newPlayer.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            newPlayer.play()
        }

        func replay() {
            player?.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            player?.play()
        }

        func cleanup() {
            if let obs = endObserver {
                NotificationCenter.default.removeObserver(obs)
                endObserver = nil
            }
            player?.pause()
            player = nil
        }

        deinit {
            cleanup()
        }
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    public func makeNSView(context: Context) -> AVPlayerView {
        let playerView = AVPlayerView()
        playerView.wantsLayer = true
        playerView.layer?.backgroundColor = NSColor.black.cgColor
        playerView.controlsStyle = .inline
        playerView.showsFullScreenToggleButton = true
        playerView.videoGravity = .resizeAspect
        context.coordinator.setupPlayer(with: videoPath, in: playerView)
        return playerView
    }

    public func updateNSView(_ nsView: AVPlayerView, context: Context) {
        context.coordinator.setupPlayer(with: videoPath, in: nsView)
    }

    public static func dismantleNSView(_ nsView: AVPlayerView, coordinator: Coordinator) {
        coordinator.cleanup()
        nsView.player = nil
    }
}
