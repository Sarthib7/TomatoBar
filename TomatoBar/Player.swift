import AVFoundation
import SwiftUI

enum TBSound: String {
    case windup, ding, ticking, lofi
}

class TBPlayer: ObservableObject {
    private var windupSound: AVAudioPlayer
    private var dingSound: AVAudioPlayer
    private var tickingSound: AVAudioPlayer
    private var lofiSound: AVAudioPlayer
    private var ambienceIsPlaying = false
    private var previewingSound: TBSound?

    /* File names (without extension) of user-chosen sounds; absent means default */
    @Published private(set) var customSoundNames: [TBSound: String] = [:]
    private var customSoundURLs: [TBSound: URL] = [:]

    @AppStorage("windupVolume") var windupVolume: Double = 1.0 {
        didSet {
            setVolume(windupSound, windupVolume)
        }
    }
    @AppStorage("dingVolume") var dingVolume: Double = 1.0 {
        didSet {
            setVolume(dingSound, dingVolume)
        }
    }
    @AppStorage("tickingVolume") var tickingVolume: Double = 1.0 {
        didSet {
            setVolume(tickingSound, tickingVolume)
        }
    }
    @AppStorage("lofiVolume") var lofiVolume: Double = 1.0 {
        didSet {
            setVolume(lofiSound, lofiVolume)
        }
    }
    /* Which looping sound plays during work: "lofi" or "ticking" */
    @AppStorage("workAmbience") var workAmbience: String = "lofi"

    private func setVolume(_ sound: AVAudioPlayer, _ volume: Double) {
        sound.setVolume(Float(volume), fadeDuration: 0)
    }

    init() {
        windupSound = TBPlayer.defaultPlayer(.windup)
        dingSound = TBPlayer.defaultPlayer(.ding)
        tickingSound = TBPlayer.defaultPlayer(.ticking)
        lofiSound = TBPlayer.defaultPlayer(.lofi)

        for sound in [TBSound.windup, .ding, .ticking, .lofi] {
            guard let bookmark = UserDefaults.standard.data(forKey: bookmarkKey(sound)) else {
                continue
            }
            do {
                try loadCustomSound(sound, bookmark: bookmark)
            } catch {
                logger.append(event: TBLogEventSoundLoadError(sound: sound, error: error))
                UserDefaults.standard.removeObject(forKey: bookmarkKey(sound))
            }
        }

        setVolume(windupSound, windupVolume)
        setVolume(dingSound, dingVolume)
        setVolume(tickingSound, tickingVolume)
        setVolume(lofiSound, lofiVolume)
    }

    private static func defaultPlayer(_ sound: TBSound) -> AVAudioPlayer {
        /*
         * The lo-fi loop is not bundled to keep the app small: it is downloaded
         * from the repository and loaded as a custom sound. Its default is
         * silence until a file is chosen.
         */
        let data = NSDataAsset(name: sound.rawValue)?.data ?? silentSoundData()
        do {
            return try preparedPlayer(
                AVAudioPlayer(data: data, fileTypeHint: AVFileType.wav.rawValue),
                sound
            )
        } catch {
            fatalError("Error initializing players: \(error)")
        }
    }

    /* 0.1 s of silence as a minimal WAV file */
    private static func silentSoundData() -> Data {
        let sampleRate = 44100
        let frames = sampleRate / 10
        var data = Data(capacity: 44 + frames * 2)

        func append(_ string: String) { data.append(contentsOf: Array(string.utf8)) }
        func append16(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        func append32(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }

        append("RIFF")
        append32(UInt32(36 + frames * 2))
        append("WAVE")
        append("fmt ")
        append16(16) // format chunk size
        append16(1) // PCM
        append16(1) // mono
        append32(UInt32(sampleRate))
        append32(UInt32(sampleRate * 2)) // byte rate
        append16(2) // block align
        append16(16) // bits per sample
        append("data")
        append32(UInt32(frames * 2))
        data.append(Data(count: frames * 2))
        return data
    }

    private static func preparedPlayer(_ player: AVAudioPlayer, _ sound: TBSound) -> AVAudioPlayer {
        if sound == .ticking || sound == .lofi {
            player.numberOfLoops = -1
        }
        player.prepareToPlay()
        return player
    }

    private func bookmarkKey(_ sound: TBSound) -> String {
        return "\(sound.rawValue)SoundBookmark"
    }

    private func player(_ sound: TBSound) -> AVAudioPlayer {
        switch sound {
        case .windup: return windupSound
        case .ding: return dingSound
        case .ticking: return tickingSound
        case .lofi: return lofiSound
        }
    }

    private func volume(_ sound: TBSound) -> Double {
        switch sound {
        case .windup: return windupVolume
        case .ding: return dingVolume
        case .ticking: return tickingVolume
        case .lofi: return lofiVolume
        }
    }

    private func replacePlayer(_ sound: TBSound, with newPlayer: AVAudioPlayer) {
        let oldPlayer = player(sound)
        oldPlayer.stop()
        switch sound {
        case .windup: windupSound = newPlayer
        case .ding: dingSound = newPlayer
        case .ticking: tickingSound = newPlayer
        case .lofi: lofiSound = newPlayer
        }
        setVolume(newPlayer, volume(sound))
    }

    /* Resolves a security-scoped bookmark and swaps in a player for the file it points to */
    private func loadCustomSound(_ sound: TBSound, bookmark: Data) throws {
        var isStale = false
        let url = try URL(resolvingBookmarkData: bookmark,
                          options: .withSecurityScope,
                          bookmarkDataIsStale: &isStale)
        let accessing = url.startAccessingSecurityScopedResource()
        defer {
            if accessing {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let player = TBPlayer.preparedPlayer(try AVAudioPlayer(data: Data(contentsOf: url)), sound)
        if isStale {
            UserDefaults.standard.set(try makeBookmark(url), forKey: bookmarkKey(sound))
        }
        replacePlayer(sound, with: player)
        customSoundNames[sound] = url.deletingPathExtension().lastPathComponent
        customSoundURLs[sound] = url
    }

    private func makeBookmark(_ url: URL) throws -> Data {
        return try url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
                                    includingResourceValuesForKeys: nil,
                                    relativeTo: nil)
    }

    func customSoundURL(_ sound: TBSound) -> URL? {
        return customSoundURLs[sound]
    }

    /* Uses a user-chosen file, falling back to the default sound if it can't be loaded */
    func setCustomSound(_ sound: TBSound, url: URL) {
        do {
            let bookmark = try makeBookmark(url)
            try loadCustomSound(sound, bookmark: bookmark)
            UserDefaults.standard.set(bookmark, forKey: bookmarkKey(sound))
        } catch {
            logger.append(event: TBLogEventSoundLoadError(sound: sound, error: error))
            resetSound(sound)
            return
        }
        preview(sound)
    }

    func resetSound(_ sound: TBSound) {
        UserDefaults.standard.removeObject(forKey: bookmarkKey(sound))
        customSoundNames[sound] = nil
        customSoundURLs[sound] = nil
        replacePlayer(sound, with: TBPlayer.defaultPlayer(sound))
        preview(sound)
    }

    /* While the work ambience is playing, previewing that same sound just
     * keeps it looping; otherwise the sound plays once */
    private func preview(_ sound: TBSound) {
        stopPreview()
        let player = player(sound)
        if sound == .ticking || sound == .lofi {
            if ambienceIsPlaying && sound == workAmbienceSound() {
                player.play()
                return
            }
            player.numberOfLoops = 0
        }
        player.currentTime = 0
        player.play()
        previewingSound = sound
    }

    func stopPreview() {
        guard let sound = previewingSound else {
            return
        }
        previewingSound = nil
        player(sound).stop()
        if sound == .ticking || sound == .lofi {
            player(sound).numberOfLoops = -1
        }
    }

    func playWindup() {
        windupSound.play()
    }

    func playDing() {
        dingSound.play()
    }

    private func workAmbienceSound() -> TBSound {
        workAmbience == "ticking" ? .ticking : .lofi
    }

    /* Plays the configured looping sound for the whole work interval */
    func startWorkAmbience() {
        let sound = workAmbienceSound()
        if previewingSound == sound {
            stopPreview()
        }
        ambienceIsPlaying = true
        player(sound).play()
    }

    func stopWorkAmbience() {
        ambienceIsPlaying = false
        player(.ticking).stop()
        player(.lofi).stop()
    }

    /* Applies a picker change right away when work is running */
    func workAmbienceChanged() {
        guard ambienceIsPlaying else {
            return
        }
        stopWorkAmbience()
        startWorkAmbience()
    }
}
