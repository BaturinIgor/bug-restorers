# Info.plist additions (Bug Restorers)

Add these keys to the app target's Info.plist (Xcode: target > Info, or open Info.plist as source code).
Values below are for development. Before release replace the **TEST** AdMob app id with your real one
(and the ad unit ids in `GameCore/AdsService.swift > AdUnitIDs`).

## Keys

| Key | Value | Why |
|---|---|---|
| `GADApplicationIdentifier` | `ca-app-pub-3940256099942544~1458002511` | AdMob app id. This is Google's public **TEST** id. The SDK crashes at start without this key. |
| `NSUserTrackingUsageDescription` | see below | Text of the ATT prompt (asked after level 3). |
| `SKAdNetworkItems` | list below | Install attribution for Google ads (and its mediation partners). |
| `ITSAppUsesNonExemptEncryption` | `NO` | Only HTTPS/system crypto is used; skips the export compliance question on every upload. |
| `UISupportedInterfaceOrientations` | `UIInterfaceOrientationPortrait` | Portrait only (iPhone). |
| `UIRequiresFullScreen` | `YES` | No split view / slide over needs. |

`UIBackgroundModes` is **not** needed (local notifications and StoreKit 2 work without it).

Do not add `FirebaseAppDelegateProxyEnabled` (leave the default). `GoogleService-Info.plist` is a separate file
in the target, not part of Info.plist.

### NSUserTrackingUsageDescription (en)

> Your data will be used to show you more relevant ads and keep the game free.

The text is localized in `Resources/InfoPlist.xcstrings` (20 languages, the same list as `Localizable.xcstrings`);
Xcode compiles it into `<lang>.lproj/InfoPlist.strings`, checked by `StoreHonestyTests.testTrackingPromptIsLocalizedInEveryLanguage`.
The English value there must stay equal to the one in `project.yml`. Russian:

> Данные помогут показывать более подходящую рекламу, чтобы игра оставалась бесплатной.

## Source snippet

```xml
<key>GADApplicationIdentifier</key>
<!-- TEST app id from Google. Replace with your AdMob app id before release. -->
<string>ca-app-pub-3940256099942544~1458002511</string>

<key>NSUserTrackingUsageDescription</key>
<string>Your data will be used to show you more relevant ads and keep the game free.</string>

<key>ITSAppUsesNonExemptEncryption</key>
<false/>

<key>UIRequiresFullScreen</key>
<true/>

<key>UISupportedInterfaceOrientations</key>
<array>
    <string>UIInterfaceOrientationPortrait</string>
</array>

<key>SKAdNetworkItems</key>
<array>
    <!-- Google (required) -->
    <dict><key>SKAdNetworkIdentifier</key><string>cstr6suwn9.skadnetwork</string></dict>
    <!-- Third-party buyers recommended by Google for AdMob. Re-check the current list at
         https://developers.google.com/admob/ios/3p-skadnetworks before each release. -->
    <dict><key>SKAdNetworkIdentifier</key><string>4fzdc2evr5.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>2fnua5tdw4.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>ydx93a7ass.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>p78axxw29g.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>v72qych5uu.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>ludvb6z3bs.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>cp8zw746q7.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>3sh42y64q3.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>c6k4g5qg8m.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>s39g8k73mm.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>3qy4746246.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>hs6bdukanm.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>mlmmfzh3r3.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>v4nxqhlyqp.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>wzmmz9fp6w.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>su67r6k2v3.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>yclnxrl5pm.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>t38b2kh725.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>7ug5zh24hu.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>gta9lk7p23.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>vutu7akeur.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>y5ghdn5j9k.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>n6fk4nfna4.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>v9wttpbfk9.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>n38lu8286q.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>47vhws6wlr.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>kbd757ywx3.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>9t245vhmpl.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>a2p9lx4jpn.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>22mmun2rn5.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>44jx6755aq.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>k674qkevps.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>4468km3ulz.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>2u9pt9hc89.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>8s468mfl3y.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>klf5c3l5u5.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>ppxm28t8ap.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>kbmxgpxpgc.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>uw77j35x4d.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>578prtvx9j.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>4dzt52r2t5.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>tl55sbb4fm.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>c3frkrj4fj.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>e5fvkxwrpn.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>8c4e2ghe7u.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>3rd42ekr43.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>97r2b46745.skadnetwork</string></dict>
    <dict><key>SKAdNetworkIdentifier</key><string>3qcr597p9d.skadnetwork</string></dict>
</array>
```

## Capabilities (Signing & Capabilities tab, not Info.plist)

- **In-App Purchase**.
- **Game Center**.
- **iCloud > Key-value storage** (save backup; without it `SaveStore` just skips the cloud copy).
- **Push Notifications is NOT needed** (only local notifications).

## Resources to add to the target

`RemoteConfigDefaults.plist`, `cards_bugs.json`, `PrivacyInfo.xcprivacy`, `GoogleService-Info.plist`
(downloaded from Firebase, not committed). Optional: `music_main.m4a` (CC0 track, picked up by `SoundEngine`).
