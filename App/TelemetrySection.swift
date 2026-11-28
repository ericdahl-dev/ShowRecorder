import Recording
import SwiftUI
import Telemetry

/// Settings › Share crash reports and usage (ADR 0007, #1026). Shown only where the build sends them
/// (`TelemetryAvailability`, every build). Off stops both and deletes this install's random ID. Debug and TestFlight
/// builds also get Send test error (`TestErrorAvailability`), which sends one report to prove the path works.
struct TelemetrySection: View {
    @State private var sharing = TelemetryConsent.isOn()
    @State private var testErrorSent = false

    var body: some View {
        if TelemetryAvailability.isAvailableInThisBuild {
            Section {
                Toggle("Share crash reports and usage", isOn: $sharing)
                    .onChange(of: sharing) { _, on in
                        AppTelemetry.shared.setSharing(on)
                        testErrorSent = false
                    }
                if sharing, TestErrorAvailability.isAvailableInThisBuild {
                    Button(testErrorSent ? "Test error sent" : "Send test error") {
                        AppTelemetry.shared.report(.test)
                        testErrorSent = true
                    }
                    .disabled(testErrorSent)
                }
            } footer: {
                Text("Crash reports go to the developer's GlitchTip server, and usage (Takes started and stopped, Shows, the Drive, the Mixer Link) to PostHog, with a random ID for this install. Never your recordings, Show names, notes or channel names. Turning it off deletes the ID.")
            }
        }
    }
}
