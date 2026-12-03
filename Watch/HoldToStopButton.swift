import SwiftUI
import WatchRemote

/// Stop on the wrist needs a press and hold (#100): a stray tap mid-song is the worst outcome. A ring fills over a
/// second while held; letting go early does nothing. VoiceOver's double tap can't press and hold, so it asks first
/// instead of stopping at once (#1019).
struct HoldToStopButton: View {
    static let holdSeconds = 1.0
    /// VoiceOver's action: ask "Stop the Take?".
    let askFirst: () -> Void
    /// The hold finished: stop.
    let action: () -> Void
    @State private var holding = false

    var body: some View {
        ZStack {
            Circle().stroke(.gray.opacity(0.4), lineWidth: 4)
            Circle()
                .trim(from: 0, to: holding ? 1 : 0)
                .stroke(.red, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                // The fill is how long is left to hold, not decoration, so it runs even with Reduce Motion.
                .animation(holding ? .linear(duration: Self.holdSeconds) : .none, value: holding)
            Image(systemName: "stop.fill").font(.title3).foregroundStyle(.red)
        }
        .frame(width: 56, height: 56)
        .contentShape(Circle())
        .onLongPressGesture(minimumDuration: Self.holdSeconds) {
            holding = false
            action()
        } onPressingChanged: { pressing in
            holding = pressing
        }
        .accessibilityLabel("Stop")
        .accessibilityHint(WatchRemoteModel.stopHintText)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { askFirst() }
    }
}
