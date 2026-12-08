//
//  ConsentService.swift
//  GameCore
//
//  GDPR consent via Google UMP (shown only in EEA/UK) and the App Tracking
//  Transparency prompt (asked after level 3, not at first launch).
//
//  Uses the UMP Swift names of SDK 3.x (ConsentInformation.shared, RequestParameters,
//  ConsentForm). In UMP 2.x they are UMPConsentInformation.sharedInstance,
//  UMPRequestParameters, UMPConsentForm.
//

import Foundation
import Combine
import UIKit
import AppTrackingTransparency
#if canImport(UserMessagingPlatform)
import UserMessagingPlatform
#endif

@MainActor
final class ConsentService: ObservableObject {
    static let shared = ConsentService()

    /// True once UMP says ads may be requested (or UMP is not linked).
    @Published private(set) var canRequestAds: Bool = false
    @Published private(set) var consentGathered: Bool = false

    private let store: SaveStore

    init(store: SaveStore? = nil) {
        self.store = store ?? SaveStore.shared
        #if canImport(UserMessagingPlatform)
        canRequestAds = ConsentInformation.shared.canRequestAds
        #else
        canRequestAds = true
        #endif
    }

    /// Requests the UMP consent status and shows the form if required. Logs consent_shown /
    /// consent_result. Starts AdsService when ads may be requested. Call on the consent screen.
    func gatherConsent() async {
        #if canImport(UserMessagingPlatform)
        let params = RequestParameters()
        #if DEBUG
        // To test the EEA form on a device, add its hashed id (printed in the console):
        // let debug = DebugSettings(); debug.geography = .EEA; debug.testDeviceIdentifiers = ["..."]
        // params.debugSettings = debug
        #endif
        let updateError: Error? = await withCheckedContinuation { (cont: CheckedContinuation<Error?, Never>) in
            ConsentInformation.shared.requestConsentInfoUpdate(with: params) { error in
                cont.resume(returning: error)
            }
        }
        if let updateError {
            Analytics.log(.errorShown(kind: "consent", code: String((updateError as NSError).code)))
        }
        if ConsentInformation.shared.consentStatus == .required, let vc = CoreUI.topViewController() {
            Analytics.log(.consentShown)
            let formError: Error? = await withCheckedContinuation { (cont: CheckedContinuation<Error?, Never>) in
                ConsentForm.loadAndPresentIfRequired(from: vc) { error in
                    cont.resume(returning: error)
                }
            }
            if let formError {
                Analytics.log(.errorShown(kind: "consent_form", code: String((formError as NSError).code)))
            }
        }
        let status: String
        switch ConsentInformation.shared.consentStatus {
        case .obtained: status = "obtained"
        case .notRequired: status = "not_required"
        default: status = "denied"
        }
        Analytics.log(.consentResult(status: status))
        canRequestAds = ConsentInformation.shared.canRequestAds
        #else
        Analytics.log(.consentResult(status: "not_required"))
        canRequestAds = true
        #endif
        consentGathered = true
        if canRequestAds { AdsService.shared.start() }
    }

    /// Returning players: refreshes the UMP status every launch (Google requirement), shows the form
    /// only if consent is required again (e.g. expired), then starts ads. No analytics unless a form shows.
    func refreshOnLaunch() async {
        #if canImport(UserMessagingPlatform)
        let params = RequestParameters()
        _ = await withCheckedContinuation { (cont: CheckedContinuation<Error?, Never>) in
            ConsentInformation.shared.requestConsentInfoUpdate(with: params) { error in
                cont.resume(returning: error)
            }
        }
        if ConsentInformation.shared.consentStatus == .required {
            await gatherConsent()
            return
        }
        canRequestAds = ConsentInformation.shared.canRequestAds
        #else
        canRequestAds = true
        #endif
        consentGathered = true
        if canRequestAds { AdsService.shared.start() }
    }

    /// Settings needs a "Privacy options" row when this is true (EEA users can change consent).
    var privacyOptionsRequired: Bool {
        #if canImport(UserMessagingPlatform)
        return ConsentInformation.shared.privacyOptionsRequirementStatus == .required
        #else
        return false
        #endif
    }

    /// Opens the UMP privacy options form (Settings).
    func presentPrivacyOptions() {
        #if canImport(UserMessagingPlatform)
        guard let vc = CoreUI.topViewController() else { return }
        ConsentForm.presentPrivacyOptionsForm(from: vc) { [weak self] error in
            Task { @MainActor in
                if let error {
                    Analytics.log(.errorShown(kind: "consent_form", code: String((error as NSError).code)))
                }
                self?.canRequestAds = ConsentInformation.shared.canRequestAds
            }
        }
        #endif
    }

    // MARK: ATT

    /// Shows the ATT prompt once, only after the player has completed level 3.
    /// Logs att_prompt_shown / att_result.
    func requestTrackingIfNeeded() async {
        guard store.state.maxLevel > 3, !store.state.attAsked else { return }
        guard ATTrackingManager.trackingAuthorizationStatus == .notDetermined else {
            store.update { $0.attAsked = true }
            return
        }
        // ATT only shows while the app is active.
        guard UIApplication.shared.applicationState == .active else { return }
        store.update { $0.attAsked = true }
        Analytics.log(.attPromptShown)
        let status: ATTrackingManager.AuthorizationStatus = await withCheckedContinuation { cont in
            ATTrackingManager.requestTrackingAuthorization { s in
                cont.resume(returning: s)
            }
        }
        let name: String
        switch status {
        case .authorized: name = "authorized"
        case .restricted: name = "restricted"
        default: name = "denied"
        }
        Analytics.log(.attResult(status: name))
    }
}
