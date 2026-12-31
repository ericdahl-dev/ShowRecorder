import Foundation
import MixerLink
@testable import Recording
import Testing

/// The choice for the last two USB Channels of the standard routing (#1400): the inputs there (the default) or the main
/// mix, on the X Air. The X32 offers only the inputs on 31-32 for now (#1406).
@Suite("Last two USB Channels")
struct LastTwoSettingTests {
    func defaults() -> UserDefaults {
        let name = "LastTwoSettingTests-\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    @Test("The inputs until the operator chooses, and the choice is kept between launches")
    func persisted() {
        let defaults = defaults()
        #expect(LastTwoUSBChannelsSetting.load(from: defaults) == .inputs)
        LastTwoUSBChannelsSetting.save(.mainMix, to: defaults)
        #expect(LastTwoUSBChannelsSetting.load(from: defaults) == .mainMix)
        LastTwoUSBChannelsSetting.save(.inputs, to: defaults)
        #expect(LastTwoUSBChannelsSetting.load(from: defaults) == .inputs)
    }

    @Test("Something unreadable under the key reads as the inputs")
    func unreadable() {
        let defaults = defaults()
        defaults.set("monitor", forKey: LastTwoUSBChannelsSetting.key)
        #expect(LastTwoUSBChannelsSetting.load(from: defaults) == .inputs)
    }

    @Test("On the X Air the choice holds; on the X32 it is always the inputs, with a plain line saying why")
    func perFamily() {
        #expect(RoutingCheck.lastTwo(.mainMix, for: .xAir(.standard(lastTwo: .inputs))) == .mainMix)
        #expect(RoutingCheck.lastTwo(.inputs, for: .xAir(.standard(lastTwo: .inputs))) == .inputs)
        #expect(RoutingCheck.lastTwo(.mainMix, for: .x32(.standard())) == .inputs)
        #expect(RoutingCheck.x32MainMixNote == "Recording the main mix on USB 31-32 isn't offered on X32 yet.")
    }

    @Test("The choice changes what the X Air's standard routing puts on USB 17-18, and what the check expects there")
    func choiceFeedsTheFixAndTheJudge() throws {
        let inputs = USBSendRouting.xAir(.standard(lastTwo: .inputs))
        let toMainMix = try #require(RoutingFix.changes(to: inputs, lastTwo: RoutingCheck.lastTwo(.mainMix, for: inputs)))
        #expect(RoutingFix.changeLines(toMainMix, from: inputs) == ["USB 17: Aux in L (AIN) → Main L (PRE)", "USB 18: Aux in R (AIN) → Main R (PRE)"])
        #expect(RoutingCheck.judge(.xAir(.standard(lastTwo: .mainMix)), lastTwo: .mainMix).isFine)
        #expect(!RoutingCheck.judge(.xAir(.standard(lastTwo: .mainMix)), lastTwo: .inputs).isFine)
    }
}
