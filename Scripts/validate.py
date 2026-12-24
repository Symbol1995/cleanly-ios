#!/usr/bin/env python3
from pathlib import Path
import json, plistlib, re, struct

root = Path(__file__).resolve().parents[1]
res = root / "Resources"
plist = plistlib.loads((res / "Info.plist").read_bytes())
manifest = plistlib.loads((res / "PrivacyInfo.xcprivacy").read_bytes())
assert plist["UISupportedInterfaceOrientations"] == ["UIInterfaceOrientationPortrait"]
assert plist["CFBundleLocalizations"] == ["en", "de", "ar"]
assert "NSPhotoLibraryUsageDescription" in plist
assert manifest["NSPrivacyTracking"] is False
assert "NSPrivacyTrackingDomains" not in manifest
reasons = {r["NSPrivacyAccessedAPIType"]: set(r["NSPrivacyAccessedAPITypeReasons"])
           for r in manifest["NSPrivacyAccessedAPITypes"]}
assert reasons == {"NSPrivacyAccessedAPICategoryUserDefaults":{"CA92.1"},
                   "NSPrivacyAccessedAPICategoryDiskSpace":{"85F4.1", "E174.1"}}
catalog = json.loads((res / "Localizable.xcstrings").read_text())["strings"]
for file in ("Localizable.xcstrings", "InfoPlist.xcstrings"):
    strings = json.loads((res / file).read_text())["strings"]
    for key, entry in strings.items():
        assert set(entry["localizations"]) == {"en", "de", "ar"}, key
        for locale, translation in entry["localizations"].items():
            val = translation["stringUnit"]["value"]
            assert val.strip(), (key, locale)
            assert sorted(re.findall(r"%lld|%@", key)) == sorted(re.findall(r"%lld|%@", val)), (key,locale,val)
source = "\n".join(p.read_text() for folder in ("App","Models","Services","Views") for p in (root / folder).glob("*.swift"))
assert "TODO" not in source
assert "isNetworkAccessAllowed = true" not in source
assert 'PHAssetChangeRequest.deleteAssets(assets)' in source
assert 'Transaction.currentEntitlements' in source
assert 'VNGenerateImageFeaturePrintRequest()' in source
assert 'cleanly_pro_yearly' in source and 'cleanly_pro_monthly' in source
assert 'PhotoAccess.delete(ids)' in source
# Find literal user-facing strings for the explicit UI functions (interpolated strings use format keys).
for match in re.finditer(r'(?:Text|Button|Label|Section|LabeledContent|Link|PrimaryButton\(title:|EmptyMessage\(title:)\(?(?:\s*title:\s*)?"([^"\\]*?)"', source):
    key = match.group(1)
    if key and key not in {"—","•"}:
        assert key in catalog, f"Missing localized key: {key}"
config = json.loads((res / "Cleanly.storekit").read_text())
products = {s["productID"]:s for g in config["subscriptionGroups"] for s in g["subscriptions"]}
assert set(products) == {"cleanly_pro_yearly","cleanly_pro_monthly"}
assert products["cleanly_pro_yearly"]["introductoryOffer"]["subscriptionPeriod"] == "P1W"
assert products["cleanly_pro_monthly"]["recurringSubscriptionPeriod"] == "P1M"
icon = (res / "Assets.xcassets/AppIcon.appiconset/AppIcon.png").read_bytes()
assert icon[:8] == b"\x89PNG\r\n\x1a\n" and struct.unpack(">II",icon[16:24]) == (1024,1024)
project = (root / "project.yml").read_text()
for expected in ['app.cleanly.cleaner','TARGETED_DEVICE_FAMILY: "1"','IPHONEOS_DEPLOYMENT_TARGET: "17.0"','Resources/Info.plist']:
    assert expected in project
print(f"Passed: {len(catalog)} localized string keys (en/de/ar), manifests, StoreKit products/trial, project settings, app icon and deletion/privacy invariants.")
