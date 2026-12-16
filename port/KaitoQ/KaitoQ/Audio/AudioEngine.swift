import Foundation
import AVFoundation
import AudioToolbox

/// 1995년 Win16 원작의 MCI(시퀀서 MIDI / WAV) 사운드를 iOS AVFoundation 으로 재생한다.
///
/// - BGM(.MID): `AVMIDIPlayer`(시스템 DLS 사운드뱅크)로 재생, 기본 루프.
///   `playBGM(_:once:then:)` 로 1회 재생 후 다른 곡으로 넘길 수 있다.
/// - SFX(.WAV): `AVAudioPlayer` 풀(동시 재생 지원). 8-bit 11025Hz 모노 원본 그대로 재생.
/// - 오디오 세션: `.ambient`(무음 스위치 존중, 다른 앱 오디오와 믹스). 전화/인터럽션 시 일시정지 후 재개.
final class AudioEngine: ObservableObject {
    @Published var musicEnabled = true {
        didSet {
            if musicEnabled { resumeBGM() } else { haltBGM() }
        }
    }
    @Published var sfxEnabled = true

    private var midiPlayer: AVMIDIPlayer?
    private var currentBGM: String?
    /// 마지막으로 요청된 BGM(음악 토글·인터럽션 후 재개용).
    private var requestedBGM: String?
    private var bgmLoop = true
    private var pendingNextBGM: String?
    private var pausedPosition: TimeInterval?

    private var sfxPlayers: [AVAudioPlayer] = []
    private var urlCache: [String: URL] = [:]
    private let session = AVAudioSession.sharedInstance()

    init() {
        configureSession()
        NotificationCenter.default.addObserver(self, selector: #selector(handleInterruption(_:)),
                                               name: AVAudioSession.interruptionNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(handleRouteChange(_:)),
                                               name: AVAudioSession.routeChangeNotification, object: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - 오디오 세션

    private func configureSession() {
        do {
            try session.setCategory(.ambient, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            print("[Audio] session error: \(error)")
        }
    }

    @objc private func handleInterruption(_ note: Notification) {
        guard let info = note.userInfo,
              let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            pausedPosition = midiPlayer?.currentPosition
            midiPlayer?.stop()
            midiPlayer = nil
            currentBGM = nil
        case .ended:
            let opts = (info[AVAudioSessionInterruptionOptionKey] as? UInt)
                .map { AVAudioSession.InterruptionOptions(rawValue: $0) } ?? []
            if opts.contains(.shouldResume) {
                try? session.setActive(true)
                resumeBGM()
            }
        @unknown default:
            break
        }
    }

    @objc private func handleRouteChange(_ note: Notification) {
        // 헤드폰 분리 등으로 세션이 끊기면 다시 활성화한다.
        try? session.setActive(true)
    }

    // MARK: - BGM (MIDI)

    private func resourceURL(_ name: String, ext: String) -> URL? {
        let key = "\(name).\(ext)"
        if let u = urlCache[key] { return u }
        guard let u = Bundle.main.url(forResource: name, withExtension: ext) else { return nil }
        urlCache[key] = u
        return u
    }

    /// BGM 재생. `once`가 true면 1회만 재생하고 `next`가 있으면 이어서 그 곡을 루프 재생한다.
    func playBGM(_ name: String, once: Bool = false, then next: String? = nil) {
        requestedBGM = name
        bgmLoop = !once
        pendingNextBGM = next
        guard musicEnabled else { return }
        if currentBGM == name, midiPlayer?.isPlaying == true { return }
        haltBGM()
        startBGM(name, from: 0)
    }

    private func startBGM(_ name: String, from position: TimeInterval = 0) {
        guard let url = resourceURL(name, ext: "MID") else {
            print("[Audio] BGM not found: \(name)")
            // 없는 곡이면 다음 곡으로 넘어간다.
            if let next = pendingNextBGM {
                pendingNextBGM = nil
                playBGM(next)
            }
            return
        }
        do {
            let player = try AVMIDIPlayer(contentsOf: url, soundBankURL: nil)
            player.prepareToPlay()
            if position > 0 { player.currentPosition = position }
            midiPlayer = player
            currentBGM = name
            pausedPosition = nil
            playCurrent(name)
        } catch {
            print("[Audio] MIDI init failed for \(name): \(error)")
            if let next = pendingNextBGM {
                pendingNextBGM = nil
                playBGM(next)
            }
        }
    }

    private func playCurrent(_ name: String) {
        guard let p = midiPlayer, musicEnabled, currentBGM == name else { return }
        p.play { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.musicEnabled, self.currentBGM == name else { return }
                if self.bgmLoop {
                    p.currentPosition = 0
                    self.playCurrent(name)
                } else if let next = self.pendingNextBGM {
                    self.pendingNextBGM = nil
                    self.currentBGM = nil
                    self.midiPlayer = nil
                    self.playBGM(next)
                }
            }
        }
    }

    /// 플레이어만 정지(요청 곡은 유지 — 토글/인터럽션 후 재개용).
    private func haltBGM() {
        midiPlayer?.stop()
        midiPlayer = nil
        currentBGM = nil
    }

    /// 요청 곡을 완전히 정지하고 초기화.
    func stopBGM() {
        haltBGM()
        requestedBGM = nil
        pendingNextBGM = nil
    }

    private func resumeBGM() {
        guard let req = requestedBGM, currentBGM == nil else { return }
        let pos = pausedPosition ?? 0
        pausedPosition = nil
        startBGM(req, from: pos)
    }

    /// 현재 재생 중인 BGM 이름(디버그/테스트용).
    var playingBGM: String? { currentBGM }

    // MARK: - SFX (WAV)

    func playSFX(_ name: String) {
        guard sfxEnabled else { return }
        guard let url = resourceURL(name, ext: "WAV") else {
            print("[Audio] SFX not found: \(name)")
            return
        }
        // 끝난 플레이어 정리 후 새 플레이어 추가(동시 재생 지원, 최대 12개)
        sfxPlayers.removeAll { !$0.isPlaying }
        if sfxPlayers.count >= 12 { sfxPlayers.removeFirst() }
        guard let p = try? AVAudioPlayer(contentsOf: url) else {
            print("[Audio] SFX init failed: \(name)")
            return
        }
        p.prepareToPlay()
        p.play()
        sfxPlayers.append(p)
    }

    // MARK: - 전수 자가진단

    struct Probe {
        let kind: String
        let name: String
        let ok: Bool
        let detail: String
    }

    /// 번들에 포함된 모든 MID/WAV 를 실제로 로드해 재생 가능 여부·길이를 기록한다.
    func runSelfTest() -> [Probe] {
        var probes: [Probe] = []
        let files = (Bundle.main.urls(forResourcesWithExtension: nil, subdirectory: nil) ?? [])
        let mids = files.filter { $0.pathExtension.uppercased() == "MID" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        let wavs = files.filter { $0.pathExtension.uppercased() == "WAV" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        for u in mids {
            let n = u.deletingPathExtension().lastPathComponent
            do {
                let p = try AVMIDIPlayer(contentsOf: u, soundBankURL: nil)
                p.prepareToPlay()
                let d = p.duration
                probes.append(Probe(kind: "MID", name: n, ok: d > 0.1, detail: String(format: "%.1fs", d)))
            } catch {
                probes.append(Probe(kind: "MID", name: n, ok: false, detail: "\(error.localizedDescription)"))
            }
        }
        for u in wavs {
            let n = u.deletingPathExtension().lastPathComponent
            do {
                let p = try AVAudioPlayer(contentsOf: u)
                p.prepareToPlay()
                let f = p.format
                probes.append(Probe(kind: "WAV", name: n, ok: p.duration > 0.01,
                                    detail: String(format: "%.2fs %dHz %dch", p.duration, Int(f.sampleRate), f.channelCount)))
            } catch {
                probes.append(Probe(kind: "WAV", name: n, ok: false, detail: "\(error.localizedDescription)"))
            }
        }
        for pr in probes {
            print("[AudioTest] \(pr.ok ? "OK " : "FAIL") \(pr.kind) \(pr.name) \(pr.detail)")
        }
        let fail = probes.filter { !$0.ok }.count
        let summary = "[AudioTest] SUMMARY total=\(probes.count) ok=\(probes.count - fail) fail=\(fail)"
        print(summary)
        // 시뮬레이터 검증용 결과 파일(Documents/audiotest.txt)
        var report = probes.map { "\($0.ok ? "OK  " : "FAIL") \($0.kind) \($0.name) \($0.detail)" }
        report.append(summary)
        if let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            try? report.joined(separator: "\n").write(to: dir.appendingPathComponent("audiotest.txt"), atomically: true, encoding: .utf8)
        }
        return probes
    }
}
