import Foundation
import AVFoundation
import UserNotifications
#if os(macOS)
import AppKit
#endif

/// أصوات الإشعارات المدمجة مع دعم المعاينة الفورية وتخصيص نغمة كل نوع إشعار.
enum AppNotificationSound: String, CaseIterable, Identifiable, Codable, Sendable {
    case systemDefault = "system_default"
    case calmChime = "calm_chime"
    case softBell = "soft_bell"
    case waterDrop = "water_drop"
    case warmGlow = "warm_glow"
    case silent = "silent"

    var id: String { rawValue }

    var title: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .systemDefault: return isEnglish ? "System Default" : "افتراضي النظام"
        case .calmChime:     return isEnglish ? "Calm Chime" : "رنين هادئ"
        case .softBell:      return isEnglish ? "Soft Bell" : "جرس ناعم"
        case .waterDrop:     return isEnglish ? "Water Drop" : "قطرة ماء"
        case .warmGlow:      return isEnglish ? "Warm Glow" : "نغمة روحانية دافئة"
        case .silent:        return isEnglish ? "Silent (Visual Only)" : "صامت (تنبيه مرئي فقط)"
        }
    }

    var subtitle: String {
        let isEnglish = AppLanguage.current() == .english
        switch self {
        case .systemDefault: return isEnglish ? "Uses your device notification tone" : "نغمة إشعارات الجهاز الافتراضية"
        case .calmChime:     return isEnglish ? "Gentle two-note chime" : "نغمة مزدوجة لطيفة لبداية اليوم"
        case .softBell:      return isEnglish ? "Clear warm bell" : "جرس واضح غير مزعج"
        case .waterDrop:     return isEnglish ? "Crisp droplet tap" : "نقرة سريعة ومنعشة"
        case .warmGlow:      return isEnglish ? "Serene chord ideal for Adhkar" : "مناسبة لأذكار الصباح والمساء"
        case .silent:        return isEnglish ? "No sound played" : "بدون صوت"
        }
    }

    var fileName: String? {
        switch self {
        case .systemDefault, .silent: return nil
        case .calmChime: return "calm_chime.wav"
        case .softBell:  return "soft_bell.wav"
        case .waterDrop: return "water_drop.wav"
        case .warmGlow:  return "warm_glow.wav"
        }
    }

    var systemImage: String {
        switch self {
        case .systemDefault: return "bell.fill"
        case .calmChime:     return "waveform"
        case .softBell:      return "bell.and.waves.left.and.right.fill"
        case .waterDrop:     return "drop.fill"
        case .warmGlow:      return "sparkles"
        case .silent:        return "bell.slash.fill"
        }
    }

    var unNotificationSound: UNNotificationSound? {
        switch self {
        case .silent:
            return nil
        case .systemDefault:
            return .default
        case .calmChime, .softBell, .waterDrop, .warmGlow:
            guard let fileName, let url = bundleSoundURL(for: fileName) else {
                return .default
            }
            let relativeName = bundleRelativeSoundName(for: url, fallback: fileName)
            return UNNotificationSound(named: UNNotificationSoundName(rawValue: relativeName))
        }
    }

    private func bundleRelativeSoundName(for url: URL, fallback: String) -> String {
        let bundlePath = Bundle.main.bundleURL.standardizedFileURL.path
        let filePath = url.standardizedFileURL.path
        if filePath.hasPrefix(bundlePath + "/") {
            return String(filePath.dropFirst(bundlePath.count + 1))
        }
        return fallback
    }

    fileprivate func bundleSoundURL(for fileName: String) -> URL? {
        let nsName = fileName as NSString
        let base = nsName.deletingPathExtension
        let ext = nsName.pathExtension
        if let direct = Bundle.main.url(forResource: base, withExtension: ext) {
            return direct
        }
        if let inSounds = Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "Sounds") {
            return inSounds
        }
        if let inResourcesSounds = Bundle.main.url(forResource: base, withExtension: ext, subdirectory: "Resources/Sounds") {
            return inResourcesSounds
        }
        return nil
    }
}

enum NotificationSoundChannel: String, CaseIterable, Identifiable, Sendable {
    case general
    case habits
    case tasks
    case adhkar
    case goals
    case focus
    case sleep
    case routines

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general, .habits: return "تذكيرات العادات"
        case .tasks:            return "تذكيرات المهام"
        case .adhkar:           return "أذكار الصباح والمساء"
        case .goals:            return "مواعيد الأهداف"
        case .focus:            return "مؤقت التركيز"
        case .sleep:            return "تذكيرات النوم"
        case .routines:         return "تذكيرات الروتين"
        }
    }
}

@MainActor
final class NotificationSoundService {
    static let shared = NotificationSoundService()
    private var previewPlayer: AVAudioPlayer?

    private init() {}

    private static func soundStorageKey(for channel: NotificationSoundChannel) -> String {
        switch channel {
        case .general, .habits: return AppSettingsKeys.notificationSoundID
        case .adhkar:           return AppSettingsKeys.adhkarNotificationSoundID
        default:                return "appNotificationSoundID.\(channel.rawValue)"
        }
    }

    private static func muteStorageKey(for channel: NotificationSoundChannel) -> String {
        "appNotificationMuted.\(channel.rawValue)"
    }

    static func isChannelMuted(_ channel: NotificationSoundChannel, defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: muteStorageKey(for: channel))
    }

    static func setChannelMuted(_ muted: Bool, for channel: NotificationSoundChannel, defaults: UserDefaults = .standard) {
        defaults.set(muted, forKey: muteStorageKey(for: channel))
    }

    static func isWithinQuietHours(minutesOfDay: Int, defaults: UserDefaults = .standard) -> Bool {
        guard defaults.bool(forKey: AppSettingsKeys.quietHoursEnabled) else { return false }
        let start = defaults.integer(forKey: AppSettingsKeys.quietStartMinutes)
        let end = defaults.integer(forKey: AppSettingsKeys.quietEndMinutes)
        if start == end { return false }
        if start < end {
            return minutesOfDay >= start && minutesOfDay < end
        } else {
            return minutesOfDay >= start || minutesOfDay < end
        }
    }

    static func selectedSound(for channel: NotificationSoundChannel = .general, defaults: UserDefaults = .standard) -> AppNotificationSound {
        if isChannelMuted(channel, defaults: defaults) {
            return .silent
        }
        let key = soundStorageKey(for: channel)
        if let raw = defaults.string(forKey: key),
           let sound = AppNotificationSound(rawValue: raw) {
            return sound
        }
        return channel == .adhkar ? .warmGlow : .systemDefault
    }

    static func setSelectedSound(_ sound: AppNotificationSound, for channel: NotificationSoundChannel = .general, defaults: UserDefaults = .standard) {
        defaults.set(sound.rawValue, forKey: soundStorageKey(for: channel))
        if sound != .silent {
            setChannelMuted(false, for: channel, defaults: defaults)
        }
    }

    static func notificationSound(for channel: NotificationSoundChannel = .general, defaults: UserDefaults = .standard) -> UNNotificationSound? {
        selectedSound(for: channel, defaults: defaults).unNotificationSound
    }

    func playPreview(_ sound: AppNotificationSound) {
        previewPlayer?.stop()
        previewPlayer = nil

        if sound == .silent {
            return
        }

        if sound == .systemDefault {
            #if os(iOS)
            AudioServicesPlaySystemSound(1007)
            #elseif os(macOS)
            NSSound.beep()
            #endif
            return
        }

        guard let fileName = sound.fileName,
              let url = sound.bundleSoundURL(for: fileName) else {
            #if os(iOS)
            AudioServicesPlaySystemSound(1007)
            #elseif os(macOS)
            NSSound.beep()
            #endif
            return
        }

        Task { @MainActor in
            do {
                #if os(iOS)
                try await Task.detached(priority: .userInitiated) {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
                    try session.setActive(true)
                }.value
                #endif
                let player = try AVAudioPlayer(contentsOf: url)
                player.volume = 1.0
                player.prepareToPlay()
                player.play()
                self.previewPlayer = player
            } catch {
                #if os(iOS)
                AudioServicesPlaySystemSound(1007)
                #elseif os(macOS)
                NSSound(contentsOf: url, byReference: true)?.play()
                #endif
                #if DEBUG
                print("تعذّر تشغيل معاينة الصوت: \(error)")
                #endif
            }
        }
    }
}
