import Foundation
import Recording
#if os(iOS)
import StoreKit
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Whether SoundcheckPlayer is on this device. A closure so a view's tests and previews can feed it.
@MainActor
struct SoundcheckPlayerInstalledCheck {
    let isInstalled: () -> Bool

    /// iOS asks for the `soundcheckplayer` scheme (declared in LSApplicationQueriesSchemes); the Mac asks Launch Services
    /// for the bundle ID, which needs no scheme. The answer stays on the device. A Debug launch flag
    /// (`-spInstalled`, `-spNotInstalled`) overrides it for screenshots.
    static let system = SoundcheckPlayerInstalledCheck {
        if let forced = SoundcheckPlayerButtonOverride.current.installed { return forced }
        #if os(iOS)
        guard let probe = URL(string: "\(SoundcheckPlayerLink.scheme)://") else { return false }
        return UIApplication.shared.canOpenURL(probe)
        #else
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: "dev.ericdahl.SoundcheckPlayer") != nil
        #endif
    }
}

extension SoundcheckPlayerLink.Platform {
    static var current: SoundcheckPlayerLink.Platform {
        #if os(iOS)
        .iOS
        #else
        .macOS
        #endif
    }
}

#if os(iOS)
/// SoundcheckPlayer's App Store page, in Apple's own `SKStoreProductViewController`, which Apple says doesn't support
/// subclassing or embedding. So it is loaded first, then presented modally from the top view controller of the active
/// window scene, never as a SwiftUI sheet's view, and dismissed from `productViewControllerDidFinish` (the same pattern
/// as SoundcheckPlayer's ShowRecorder page). A load that finishes after a newer tap, or after the app has left the
/// front, is dropped, so a stale page is never shown and two are never stacked. If the page can't load, `failed` is
/// called and ShowRecorder stays in front; there is no web fallback (ob2, 2026-12-20).
@MainActor
enum SoundcheckPlayerStorePage {
    /// Counts taps, so a load that finishes after a newer tap is dropped.
    private static var request = 0
    /// The page's delegate, held while the page is up: the controller keeps only a weak reference.
    private static var delegate: Delegate?

    static func present(appID: String, campaignToken: String, providerToken: String,
                        failed: @escaping @MainActor () -> Void) {
        request += 1
        let mine = request
        let controller = SKStoreProductViewController()
        let delegate = Delegate()
        controller.delegate = delegate
        let parameters: [String: Any] = [
            SKStoreProductParameterITunesItemIdentifier: appID,
            SKStoreProductParameterCampaignToken: campaignToken,
            SKStoreProductParameterProviderToken: providerToken,
        ]
        Task {
            var loaded = true
            do { try await controller.loadProduct(withParameters: parameters) } catch { loaded = false }
            // A newer tap took over: this load is dropped, and the newer one presents (or fails) on its own.
            guard mine == request else { return }
            guard loaded else { failed(); return }
            // The app left the front while it loaded, or there is nothing to present from: drop it quietly.
            guard UIApplication.shared.applicationState == .active, let top = topViewController() else { return }
            // A page from an earlier tap is still up: don't stack a second one on it.
            if top is SKStoreProductViewController { return }
            Self.delegate = delegate
            top.present(controller, animated: true)
        }
    }

    /// The view controller on top in the active window scene: a SwiftUI sheet's, when one is up.
    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed { top = presented }
        return top
    }

    final class Delegate: NSObject, SKStoreProductViewControllerDelegate {
        func productViewControllerDidFinish(_ viewController: SKStoreProductViewController) {
            // StoreKit calls this on the main thread, but the protocol isn't marked so.
            MainActor.assumeIsolated {
                viewController.dismiss(animated: true)
                SoundcheckPlayerStorePage.delegate = nil
            }
        }
    }
}
#endif
