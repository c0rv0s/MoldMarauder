import AVFAudio
import OSLog
import simd

@MainActor
final class RanchSound {
    enum Cue: String {
        case boop, reveal, catchMold = "catch", dodge = "mold-dodge", confirm, lore, zap, construction
        case wormArrival = "worm-arrival", wormBurst = "worm-burst"
        case chomp = "worm-chomp", gulp = "worm-gulp"
        case keeperFaint = "keeper-faint"
        case rocketLaunch = "rocket-launch", rocketLanding = "rocket-landing"

        func volume(from source: TrailPoint, to keeper: TrailPoint) -> Float {
            let reach: Float = switch self {
            case .chomp, .gulp, .catchMold, .dodge, .boop: 14
            case .wormArrival, .wormBurst, .zap, .construction: 24
            case .rocketLaunch, .rocketLanding: 32
            default: 18
            }
            let chord = simd_distance(PlanetSurface.normal(source),PlanetSurface.normal(keeper))
            let distance = 2 * PlanetSurface.radius * asin(min(1,chord/2))
            let remaining = min(1,max(0,(reach-distance)/(reach-2)))
            return remaining * remaining
        }
    }

    static let shared = RanchSound()
    private let musicVolume: Float = 0.8
    private let fadeDuration: TimeInterval = 0.9
    private let log = Logger(subsystem: "com.SpaceyDreams.MoldMarauder.Ranch", category: "Audio")
    private var music: AVAudioPlayer?
    private var playingHabitat: Habitat?
    private var fadingMusic: AVAudioPlayer?
    private var fadeTask: Task<Void, Never>?
    private var effects: [Cue: AVAudioPlayer] = [:]

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
    }

    func updateMusic(for habitat: Habitat, enabled: Bool) {
        guard enabled else {
            stopFadingMusic()
            music?.pause()
            return
        }
        if playingHabitat == habitat, let music {
            if !music.isPlaying {
                music.volume = 0
                if music.play() { music.setVolume(musicVolume, fadeDuration: fadeDuration) }
            }
            return
        }

        guard let next = player(musicAsset(for: habitat)) else { return }
        next.numberOfLoops = -1
        next.volume = 0
        guard next.play() else { return }
        next.setVolume(musicVolume, fadeDuration: fadeDuration)

        stopFadingMusic()
        if let music, music.isPlaying {
            fadingMusic = music
            music.setVolume(0, fadeDuration: fadeDuration)
            fadeTask = Task { [weak self, fadeDuration] in
                do { try await Task.sleep(for: .seconds(fadeDuration)) }
                catch { return }
                self?.stopFadingMusic()
            }
        }
        music = next
        playingHabitat = habitat
    }

    func play(_ cue: Cue, volume: Float = 1) {
        guard volume > 0, UserDefaults.standard.object(forKey: "ranch.effects") as? Bool ?? true else { return }
        guard let effect = effects[cue] ?? player(cue.rawValue),
              !effect.isPlaying || volume > effect.volume + 0.15 || cue == .construction else { return }
        effects[cue] = effect
        effect.volume = volume
        effect.currentTime = 0
        effect.play()
    }

    private func stopFadingMusic() {
        fadeTask?.cancel()
        fadeTask = nil
        fadingMusic?.stop()
        fadingMusic = nil
    }

    private func musicAsset(for habitat: Habitat) -> String {
        switch habitat {
        case .cave: "Gloamwell Wood"
        case .forest: "Sundried Reef"
        case .yurt: "Sporeveil Jungle"
        case .apartment: "Saffron Dune Sea"
        case .yacht: "Cinderwake"
        case .space: "Willowmire"
        case .dream: "The Sleeping Court"
        case .rift: "The Broken Fold"
        case .saltern: "Vermilion Saltern"
        case .tuft: "Tumbletuft Downs"
        }
    }

    private func player(_ name: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "m4a") else {
            log.error("Missing audio asset: \(name, privacy: .public)")
            return nil
        }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.prepareToPlay()
            return player
        } catch {
            log.error("Could not load audio asset: \(name, privacy: .public)")
            return nil
        }
    }
}
