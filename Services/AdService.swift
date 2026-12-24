import SwiftUI
import UIKit
@preconcurrency import GoogleMobileAds
@preconcurrency import UserMessagingPlatform

@MainActor
protocol AdService: AnyObject {
    var canShow: Bool { get }
    func prepare(isPro: Bool) async
    func disable()
    func showInterstitial(isPro: Bool)
    func privacyOptions() async
}

@MainActor
final class GoogleAdService: NSObject, ObservableObject, AdService, FullScreenContentDelegate {
    @Published private(set) var canShow = false
    @Published private(set) var privacyOptionsRequired = false
    private var started = false
    private var preparing = false
    private var interstitial: InterstitialAd?
    private var lastInterstitial: Date?
    private var blockedForPro = false
    var enabled: Bool { Bundle.main.object(forInfoDictionaryKey: "CleanlyAdsEnabled") as? String == "YES" }
    private func id(_ key: String, fallback: String) -> String {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              !value.isEmpty, !value.contains("$(") else { return fallback }
        return value
    }
    var bannerID: String { id("CleanlyBannerAdUnitID", fallback: "ca-app-pub-3940256099942544/2934735716") }
    private var interstitialID: String { id("CleanlyInterstitialAdUnitID", fallback: "ca-app-pub-3940256099942544/4411468910") }
    static func nonPersonalizedRequest() -> Request {
        let request = Request()
        let extras = Extras()
        extras.additionalParameters = ["npa": "1"]
        request.register(extras)
        return request
    }
    func prepare(isPro: Bool) async {
        blockedForPro = isPro
        guard enabled, !isPro else { disable(); return }
        blockedForPro = false
        guard !preparing, !canShow else { return }
        preparing = true; defer { preparing = false }
        do {
            let parameters = RequestParameters()
            try await ConsentInformation.shared.requestConsentInfoUpdate(with: parameters)
            try await ConsentForm.loadAndPresentIfRequired(from: Self.presenter())
            privacyOptionsRequired = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
            guard ConsentInformation.shared.canRequestAds, !blockedForPro else { return }
            if !started {
                await MobileAds.shared.start()
                started = true
            }
            guard !blockedForPro else { return }
            canShow = true
            await loadInterstitial()
        } catch { canShow = false }
    }
    private func loadInterstitial() async {
        guard canShow else { return }
        do {
            let ad = try await InterstitialAd.load(with: interstitialID, request: Self.nonPersonalizedRequest())
            guard canShow else { return }
            interstitial = ad
            ad.fullScreenContentDelegate = self
        } catch { interstitial = nil }
    }
    func disable() { blockedForPro = true; canShow = false; interstitial = nil }
    func showInterstitial(isPro: Bool) {
        guard canShow, !isPro, !blockedForPro,
              lastInterstitial.map({ Date().timeIntervalSince($0) > 180 }) ?? true,
              let ad = interstitial, let controller = Self.presenter() else { return }
        interstitial = nil
        lastInterstitial = .now
        ad.present(from: controller)
    }
    func privacyOptions() async {
        guard enabled, !blockedForPro else { return }
        do {
            try await ConsentForm.presentPrivacyOptionsForm(from: Self.presenter())
            if !ConsentInformation.shared.canRequestAds { disable() }
        } catch { canShow = false }
    }
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        Task { await loadInterstitial() }
    }
    func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        Task { await loadInterstitial() }
    }
    static func presenter() -> UIViewController? {
        let root = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }.flatMap(\.windows)
            .first(where: \.isKeyWindow)?.rootViewController
        var current = root
        while let next = current?.presentedViewController { current = next }
        return current
    }
}

@MainActor
struct AdBanner: UIViewRepresentable {
    let unitID: String
    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: AdSizeBanner)
        banner.adUnitID = unitID
        banner.rootViewController = GoogleAdService.presenter()
        banner.load(GoogleAdService.nonPersonalizedRequest())
        return banner
    }
    func updateUIView(_ uiView: BannerView, context: Context) {}
}
