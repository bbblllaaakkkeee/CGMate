//
//  BackgroundRefresh.swift
//  CGMate
//
//  Asks iOS to wake the app now and then so glucose, the widget and the Live Activity stay current.
//  iOS decides when, usually a few times a day, so this is best effort.
//

import AVFoundation
import BackgroundTasks
import Foundation

enum BackgroundRefresh {
    static let identifier = "com.cgmate.refresh"
    static var model: AppModel?

    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { task in
            guard let task = task as? BGAppRefreshTask else { return }
            handle(task)
        }
    }

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private static func handle(_ task: BGAppRefreshTask) {
        schedule()
        let work = Task { @MainActor in
            await model?.loadData()
            if !Task.isCancelled { task.setTaskCompleted(success: model != nil) }
        }
        task.expirationHandler = {
            work.cancel()
            task.setTaskCompleted(success: false)
        }
    }
}

/// Keeps CGMate alive in the background using silent mixing audio (matching xDrip's follower keep-alive)
/// so Nightscout pulls and periodic glucose notifications continue running all day.
@MainActor
final class BackgroundKeepAlive {
    static let shared = BackgroundKeepAlive()
    static let enabledKey = "backgroundKeepAliveEnabled"

    private var audioPlayer: AVAudioPlayer?
    private var pollTimer: DispatchSourceTimer?
    private var interruptionObserver: NSObjectProtocol?
    private var isInBackground = false
    private weak var model: AppModel?

    var isEnabled: Bool {
        UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    private init() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let typeValue = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: typeValue) == .ended else { return }
            Task { @MainActor [weak self] in
                guard let self, self.isInBackground, self.isEnabled else { return }
                self.startAudioIfNeeded()
            }
        }
    }

    func enterBackground(model: AppModel) {
        self.model = model
        isInBackground = true
        guard isEnabled else {
            stop()
            return
        }
        startAudioIfNeeded()
        startPollTimer()
    }

    func enterForeground() {
        isInBackground = false
        stop()
    }

    func syncPreference(model: AppModel?) {
        self.model = model ?? self.model
        if !isEnabled {
            stop()
        } else if isInBackground {
            startAudioIfNeeded()
            startPollTimer()
        }
    }

    private func stop() {
        pollTimer?.cancel()
        pollTimer = nil
        if let audioPlayer, audioPlayer.isPlaying {
            audioPlayer.stop()
        }
    }

    private func startAudioIfNeeded() {
        if let audioPlayer, audioPlayer.isPlaying { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            if audioPlayer == nil {
                let player = try AVAudioPlayer(data: Self.makeSilentWavData(durationSeconds: 1))
                player.numberOfLoops = -1
                player.volume = 0.0
                player.prepareToPlay()
                audioPlayer = player
            }
            audioPlayer?.play()
        } catch {
            // Best effort: BGAppRefreshTask remains scheduled as fallback.
        }
    }

    private func startPollTimer() {
        pollTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: .main)
        // Poll every 5 minutes (matching CGM cadence) with 10s leeway.
        timer.schedule(deadline: .now() + 300, repeating: 300, leeway: .seconds(10))
        timer.setEventHandler { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.isInBackground, self.isEnabled else { return }
                self.startAudioIfNeeded()
                await self.model?.loadDataIfStale(maxAge: 240)
            }
        }
        timer.resume()
        pollTimer = timer
    }

    /// Generates a minimal 1-second 8kHz mono 16-bit PCM silent WAV in memory.
    private static func makeSilentWavData(durationSeconds: Int) -> Data {
        let sampleRate: UInt32 = 8000
        let numSamples = sampleRate * UInt32(max(1, durationSeconds))
        let dataSize = numSamples * 2
        var data = Data()
        func appendLE<T: FixedWidthInteger>(_ value: T) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8)
        appendLE(UInt32(36 + dataSize))
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        appendLE(UInt32(16))        // PCM chunk size
        appendLE(UInt16(1))         // PCM format
        appendLE(UInt16(1))         // Mono
        appendLE(sampleRate)
        appendLE(sampleRate * 2)    // Byte rate
        appendLE(UInt16(2))         // Block align
        appendLE(UInt16(16))        // Bits per sample
        data.append(contentsOf: "data".utf8)
        appendLE(dataSize)
        data.append(Data(count: Int(dataSize)))
        return data
    }
}
