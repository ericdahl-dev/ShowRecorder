import Foundation
import MixerLink

/// What the standard routing puts on the last two USB Channels (#1400, Eric, 2026-12-19): the inputs there (the X Air's
/// aux in L/R), the default, or the main mix L/R. Kept between launches. The X32 offers only the inputs on 31-32 for now
/// (#1406), whatever is chosen here.
public enum LastTwoUSBChannelsSetting {
    /// The key it is stored under.
    public static let key = "routingLastTwoUSBChannels"

    public static func load(from defaults: UserDefaults = .standard) -> LastTwoUSBChannels {
        defaults.string(forKey: key) == "mainMix" ? .mainMix : .inputs
    }

    public static func save(_ choice: LastTwoUSBChannels, to defaults: UserDefaults = .standard) {
        defaults.set(choice == .mainMix ? "mainMix" : "inputs", forKey: key)
    }
}

extension RoutingCheck {
    /// The choice for the last two USB Channels as it applies to `routing`'s Mixer: on the X32 always the inputs.
    public static func lastTwo(_ chosen: LastTwoUSBChannels, for routing: USBSendRouting) -> LastTwoUSBChannels {
        switch routing {
        case .xAir: chosen
        case .x32: .inputs
        }
    }

    /// Said on the X32 where the X Air offers the choice (#1406).
    public static let x32MainMixNote = "Recording the main mix on USB 31-32 isn't offered on X32 yet."
}
