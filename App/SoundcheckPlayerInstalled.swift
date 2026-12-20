import Foundation
import Recording
#if os(iOS)
import SwiftUI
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
/// The in-app App Store page for SoundcheckPlayer. If it fails to load, `onFailure` is called so the caller can open the
/// https page instead.
struct SoundcheckPlayerStoreSheet: UIViewControllerRepresentable {
    let appID: String
    let campaignToken: String
    let providerToken: String
    let onFinish: () -> Void
    let onFailure: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> SKStoreProductViewController {
        let controller = SKStoreProductViewController()
        controller.delegate = context.coordinator
        let parameters: [String: Any] = [
            SKStoreProductParameterITunesItemIdentifier: appID,
            SKStoreProductParameterCampaignToken: campaignToken,
            SKStoreProductParameterProviderToken: providerToken,
        ]
        controller.loadProduct(withParameters: parameters) { loaded, _ in
            if !loaded { DispatchQueue.main.async { onFailure() } }
        }
        return controller
    }

    func updateUIViewController(_ controller: SKStoreProductViewController, context: Context) {}

    final class Coordinator: NSObject, SKStoreProductViewControllerDelegate {
        let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }
        func productViewControllerDidFinish(_ viewController: SKStoreProductViewController) { onFinish() }
    }
}
#endif
