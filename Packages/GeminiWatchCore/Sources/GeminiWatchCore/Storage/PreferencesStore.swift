import Foundation

@MainActor
public protocol PreferencesStore: AnyObject {
    var selectedModel: GeminiModel { get set }
    var conciseReplies: Bool { get set }
}

@MainActor
public final class UserDefaultsPreferencesStore: PreferencesStore {
    private enum Keys {
        static let selectedModel = "geminiwatch.selectedModel"
        static let conciseReplies = "geminiwatch.conciseReplies"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var selectedModel: GeminiModel {
        get {
            guard let raw = defaults.string(forKey: Keys.selectedModel),
                  let model = GeminiModel(rawValue: raw) else {
                return .flash
            }
            return model
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.selectedModel)
        }
    }

    public var conciseReplies: Bool {
        get {
            if defaults.object(forKey: Keys.conciseReplies) == nil {
                return true
            }
            return defaults.bool(forKey: Keys.conciseReplies)
        }
        set {
            defaults.set(newValue, forKey: Keys.conciseReplies)
        }
    }
}
