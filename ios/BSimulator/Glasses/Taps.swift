import AVFoundation
import MediaPlayer

/// The temple taps, read from headset remote buttons:
///   play / pause -> tap,  next track -> double tap,  previous track -> long press.
/// On AirPods that's press, double press and triple press.
/// iOS only sends these to the "Now Playing" app, so we loop silent audio to stay it.
final class Taps {
    /// Called on the main thread.
    var onTap: ((Tap) -> Void)?

    private var player: AVAudioPlayer?
    private var lastFire = Date.distantPast

    func start() {
        let center = MPRemoteCommandCenter.shared()
        let map: [(MPRemoteCommand, Tap)] = [
            (center.togglePlayPauseCommand, .single),
            (center.playCommand, .single),
            (center.pauseCommand, .single),
            (center.nextTrackCommand, .double),
            (center.previousTrackCommand, .long),
        ]
        for (command, tap) in map {
            command.isEnabled = true
            command.addTarget { [weak self] _ in
                self?.fire(tap)
                return .success
            }
        }
        holdNowPlaying()
    }

    private func fire(_ tap: Tap) {
        // Some headsets send both play and toggle for one press.
        guard Date().timeIntervalSince(lastFire) > 0.25 else { return }
        lastFire = Date()
        DispatchQueue.main.async { self.onTap?(tap) }
        holdNowPlaying()
    }

    private func holdNowPlaying() {
        if player == nil {
            player = try? AVAudioPlayer(data: Self.silentWAV())
            player?.numberOfLoops = -1
        }
        player?.play()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: "B Simulator",
            MPMediaItemPropertyArtist: "Glasses",
            MPNowPlayingInfoPropertyPlaybackRate: 1.0,
        ]
        MPNowPlayingInfoCenter.default().playbackState = .playing
    }

    /// One second of 16-bit mono silence.
    private static func silentWAV(sampleRate: Int = 8000) -> Data {
        let samples = sampleRate
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + samples * 2))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(sampleRate)); append(UInt32(sampleRate * 2)); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(UInt32(samples * 2))
        data.append(Data(count: samples * 2))
        return data
    }
}
