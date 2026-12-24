# Cleanly: Photo & Storage Cleaner

Native SwiftUI iPhone cleaner, iOS 17 and later. Bundle ID: `app.cleanly.cleaner`. No backend or account. The photo library, scan results, device storage information and cleanup statistics stay on the device. StoreKit talks to Apple for subscriptions; the optional advertising integration communicates with Google, never with photo or storage information.

## Start here (Mac or GitHub Actions)

1. Install Xcode (the current stable release) and XcodeGen: `brew install xcodegen`.
2. From this folder, run `python3 Scripts/validate.py`, then `xcodegen generate`.
3. Open `Cleanly.xcodeproj`, select the Cleanly scheme, and select an iPhone simulator. Build/Run. A local StoreKit configuration supplies sandbox-style example product prices and an annual free trial. For a physical device, choose your own Apple Developer team under Signing & Capabilities (or set `DEVELOPMENT_TEAM` in the build settings).
4. Run Product > Test or use the included macOS GitHub Actions workflow. The workflow generates the project, resolves packages, runs tests against an available iPhone simulator, and performs an unsigned Release build. No generated project or signing credentials are committed.

```sh
xcodegen generate
xcodebuild -resolvePackageDependencies -project Cleanly.xcodeproj -scheme Cleanly
xcodebuild build -project Cleanly.xcodeproj -scheme Cleanly -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

The deliverable includes the full implementation and the CI workflow, not an already-signed IPA. This workspace is Linux and does not have Xcode or an iOS SDK. The Swift source was grammar-parsed and the data resources checked; actual iOS compilation, compiler warning count, simulator behavior, accessibility inspection, and physical-device PhotoKit/StoreKit tests remain unverified until the macOS workflow runs.

## File structure

- `App/CleanlyApp.swift`: root environment, lifecycle and Photos observer.
- `App/CleanlyModel.swift`: observable scanner state, authorization, trash staging, transactional deletion.
- `Models/PhotoModels.swift`: storage, media, grouping, receipt and category models.
- `Services/PhotoAccess.swift`: PhotoKit local-only image/video access, cancellable streaming size measurement, native deletion.
- `Services/PhotoScanner.swift`: actor-based scanner, dHash candidate indexing plus Vision feature prints, Laplacian sharpness.
- `Services/StorageService.swift`: local disk gauge and persistent daily/lifetime ledger.
- `Services/PurchaseService.swift`: StoreKit 2 product fetch, verified entitlements, transaction updates, restore and trial eligibility.
- `Services/AdService.swift`: Google Mobile Ads and UMP consent integration; optional banner/interstitial.
- `Views/`: dashboard, grouped/sorted lists, inline video player, swipe, trash review, summary, settings, onboarding, paywall and design system.
- `Resources/Localizable.xcstrings`, `InfoPlist.xcstrings`: English, German and Arabic; native locale/RTL.
- `Resources/Info.plist`, `PrivacyInfo.xcprivacy`, `Assets.xcassets`, `Cleanly.storekit`: application config, privacy manifest, original app icon, local subscription products.
- `Config/`: test AdMob identifiers; Debug/Release configuration.
- `Tests/`, `Scripts/`, `.github/workflows/ios.yml`: tests, localization/manifest validation and Mac CI.
- `Docs/privacy-policy.html`: proposed publishable policy for the requested URL. Customize business contact details as appropriate before deploying.

## Photo cleanup behavior

- Access: full or limited read/write Photos access. A user who denies access can continue in the app and reopen Settings. Limited access only scans authorized assets.
- The scanner never sets PhotoKit network access to true. For locally available assets it streams every exposed asset resource to count bytes, without keeping file contents or writing copies. For optimized iCloud-only items the size or preview may be unavailable; they are labeled/omitted from estimated bytes. Large local libraries can take time because iOS has no public asset file-size property. Cancel is available.
- Similarity: 256-pixel thumbnails, normalized revision-2 Vision feature-print distances, 64-bit perceptual hashes with temporal and hash-band candidates. Conservative distance threshold (0.16); groups are suggestions, not guarantees. Favorites are preferred, then highest Laplacian variance and resolution; alternatives are preselected only when opening a review. All selections can be changed. Screenshots are separate; blurry images use a heuristic threshold and may include images with intentionally shallow depth of field.
- Videos: local byte size descending by default, date sort and inline AVPlayer preview. Videos of 100 MB and up contribute to potential savings.
- Reclaimable storage deduplicates recommendations across categories; estimated resource sizes are not the same as actual filesystem allocation. Apple Photos may retain recently deleted assets for up to 30 days. The summary distinguishes estimated recovery from actual device free space and does not permanently delete Recently Deleted.
- Safety: no deletion during scan or swipe; staging only. User explicitly reviews and continues, and system Photos confirmation is required. Failed or canceled transactions do not consume allowance or increase lifetime stats. System authorization is checked before work; selection IDs are re-fetched before deletion. Free-tier usage uses the device calendar day in UserDefaults, without accounts or server enforcement.

## App Store Connect and subscription setup

Register the Bundle ID `app.cleanly.cleaner`, enable the In-App Purchase capability for your provisioning configuration if required, and create two auto-renewable subscriptions in the same subscription group:

| Product ID | Period | Introductory offer |
|---|---|---|
| cleanly_pro_yearly | One year | 7-day free trial (eligible customers only) |
| cleanly_pro_monthly | One month | None |

Set your actual localizations and prices in App Store Connect. The sample StoreKit configuration is only a local test fixture; its prices are not production prices. The application uses Apple's localized `Product.displayPrice`, checks that an annual free trial is configured and the customer is eligible, shows actual renewal price and duration prior to purchase, and supports restoration. Availability depends on App Store Connect setup and network/storefront. Pro removes the free limit and ads, including when restoring a verified entitlement. No external billing.

The requested full product name is 32 characters, exceeding Apple's 30-character limit for an App Store name. Suggested listing name: **Cleanly: Photo Cleaner** and subtitle **Storage & Duplicate Cleaner**. The Home Screen display name is Cleanly. Confirm name availability and complete privacy labels, support URL, review screenshots, contact details and subscription review assets before submission.

Required links in paywall:
- Privacy policy: https://symbol1995.github.io/meme-creator-privacy-policy/cleanly/ (returned HTTP 404 when checked on December 23, 2026; deploy the provided policy draft to this URL before submission)
- Terms: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/

## AdMob configuration

Official Google sample app/banner/interstitial IDs are injected from `Config/Common.xcconfig` into Info.plist. Debug supports optional test ads. Release defaults to ads disabled until you set real IDs and authorize an ad-enabled release. Settings exposes optional ads only when the build enables them. It is off by default, and opt-in is separate from Photos access; UMP eligibility/consent is checked before SDK initialization. Ads request non-personalized content, no ATT tracking request or photo/storage info is passed to the SDK; SDK data collection may still occur when ads are enabled. Pro always disables banners and interstitials. Interstitials occur only after a successful cleanup summary is closed, with a three-minute minimum interval.

Supply real IDs in CI as build-settings (not in source):
```sh
xcodebuild archive -project Cleanly.xcodeproj -scheme Cleanly -configuration Release \
  -destination 'generic/platform=iOS' \
  CLEANLY_ADS_ENABLED=YES \
  CLEANLY_AD_APP_ID="$ADMOB_APP_ID" \
  CLEANLY_BANNER_ID="$ADMOB_BANNER_ID" \
  CLEANLY_INTERSTITIAL_ID="$ADMOB_INTERSTITIAL_ID" \
  DEVELOPMENT_TEAM="$APPLE_TEAM_ID"
```
Configure your AdMob privacy messaging, non-personalized/non-tracking settings, privacy policy and App Store privacy answers according to the final SDK configuration. Review the current SDK's own privacy manifest and SKAdNetwork list (the app manifest itself contains no tracking domains). Do not enable mediation partners or tracking without an appropriate privacy and consent review. For a strictly offline cleaning experience keep ads disabled. The StoreKit purchase process itself needs Apple services.

## Release verification checklist

- Load sample media onto a physical iPhone (duplicates, burst shots, screenshots, blurry and sharp photos, Live Photos, several local videos and optimized iCloud-only assets). Verify counts, sorting, conservative recommendations, previews, cancellation during a large file read, and rescans after library edits. Test with 10,000+ assets for memory/time and tune similarity/blur thresholds if necessary.
- Test full, limited, denied, revoked permissions and Arabic layout direction plus large Dynamic Type, VoiceOver, dark/light appearance, reduced-motion settings and contrast.
- Stage more than 20 items, test no deletion without system confirmation, dismiss native Photos dialog, delete confirmed items, verify allowance reset at local midnight and estimated bytes/lifetime statistics after relaunch. Check native confirmation and Recently Deleted on real hardware. 
- Test monthly purchase, yearly trial, pending approval, unverified transactions, failure, cancellation, expiration, revoked/refunded purchase, restore and offline entitlement state in StoreKit testing and App Store sandbox.
- Test optional Ads Debug sample IDs with UMP configured, check Pro receives no ads, and audit final SDK report/actual data collection before enabling production ads.
- Run the macOS CI pipeline and resolve any compiler or SDK warnings before shipping. Confirm all supplied links load publicly and complete App Review submission requirements.

## API references

- [Photos resource streaming](https://developer.apple.com/documentation/photos/phassetresourcemanager/requestdata(for:options:datareceivedhandler:completionhandler:))
- [Photos changes / confirmation](https://developer.apple.com/documentation/photos/phphotolibrary/performchanges(_:completionhandler:))
- [Vision feature prints](https://developer.apple.com/documentation/vision/vngenerateimagefeatureprintrequest)
- [Privacy required reasons](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api)
- [StoreKit introductory offer eligibility](https://developer.apple.com/documentation/storekit/product/subscriptioninfo/iseligibleforintrooffer)
- [Google AdMob iOS setup](https://developers.google.com/admob/ios/quick-start)
- [Google UMP consent](https://developers.google.com/admob/ios/privacy)
- [App Store Connect name restrictions](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information/)
