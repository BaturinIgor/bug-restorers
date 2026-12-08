# Store / monetization review: Bug Restorers (StoreKit 2, VIP, gems, passes)

Date: 2026-12-08. Scope: GameCore/StoreService.swift, Products.swift, Economy.swift, PlayerState.swift, VIP.swift, Skins.swift, Gems.swift, Passes.swift, Persistence.swift (merge), UI/ShopView.swift, VIPView.swift, PassView.swift, MonthlyPassView.swift, OfferPopup.swift, SettingsView.swift, LevelStartPopup.swift (lives IAP), App/RootView.swift (auto paywall), AppBootstrap.swift (wiring). Checked against docs/01 sections 3.5, 5.1, 13–16, docs/06 section 8, GameCore/API.md.
No compiler was available, so every change was checked by reading the code against the iOS 16 / Swift 5.9 API.

## Verdict
The StoreKit 2 core was already mostly correct. I found and fixed four App Store review blockers or likely rejections (loot box odds, hard-coded USD prices) and two data-loss and robustness bugs. Some risks remain and need action before submission (see the end of this report).

## What was verified OK (no change)
- `Product.products(for:)`, `product.purchase()` with all `PurchaseResult` cases (`success`, `userCancelled`, `pending`, `@unknown default`), `VerificationResult` handling. Only `.verified` transactions are granted or finished.
- `transaction.finish()` is called after content is granted, both in the purchase path and in `Transaction.updates`.
- The `Transaction.updates` listener starts in `StoreService.start()` from `AppBootstrap.launch()`. It runs after the Remote Config fetch, which has a 3 s timeout. Unfinished transactions are re-delivered, so nothing is lost.
- Consumables are granted exactly once. Grants are deduplicated by `processedTransactionIds`, which is persisted. Refunded transactions (`revocationDate`) are not granted, and a `no_ads` refund clears the flag.
- Subscriptions: the source of truth is `product.subscription.status`. `subscribed` and `inGracePeriod` count as entitled. `RenewalInfo.willAutoRenew` and `gracePeriodExpirationDate` are read. The offline fallback is `Transaction.currentEntitlements`. Revocation becomes `.revoked`. Status is recalculated at launch, on foreground, after purchase or restore, and on every update. Rolling the device clock back is guarded (`vipNow`).
- `isEligibleForIntroOffer` gates the trial text and the CTA. Trial wording follows the "N days free, then price / period" formula.
- Restore uses `AppStore.sync()` plus entitlements and status. A Restore button is on every shop tab, in Settings and on the paywall. `AppStore.showManageSubscriptions(in:)` falls back to the account URL.
- Paywall (3.1.2): it shows the title, the benefits, and the billed price per period as the most prominent price (per-week price is a smaller secondary line). It includes the full auto-renew disclosure (`vip.terms`), Terms of Use (Apple standard EULA), Privacy Policy, Restore and Manage. The close X is visible immediately when shown full screen. No countdown timers on the paywall, the trial is never preselected, and the "current plan" cannot be rebought.
- PlayerState Codable: every nested struct (PurchaseState, VIPState, MonthlyPassState, YearAlbumState, EventProgress, DailyState, AlbumState, PlayerSettings) decodes missing or invalid keys with defaults through `KeyedDecodingContainer.value`. `race` falls back to nil. Old saves load.

## Issues found and fixed
| # | Severity | Issue | Fix (file:line) |
|---|---|---|---|
| 1 | Blocker (Guideline 3.1.1, loot boxes) | Odds were shown only on `pack_open`, after purchase. Paid products with random packs had no odds before purchase: `pack_rare`, `starter_pack` (rare pack), the gold and platinum season pass tracks, and the monthly pass premium (gold packs). The review notes in docs/06 claim "Shop > Rare Card Packs > Odds". | New `PackOddsButton` and `PackOddsSheet` (UI/ShopView.swift:628, :662). They use the same `Album.oddsTable` / `cardsPerPack` / `guaranteedRarity` / gold-block data as pack_open, and log `pack_odds_view`. Added at: ProductTile UI/ShopView.swift:566, starter card :311, OfferPopup UI/OfferPopup.swift:71, season pass UI/PassView.swift:104 (+ `paidTrackPackTypes` :108), monthly pass UI/MonthlyPassView.swift:34 (+ `premiumPackTypes` :73) |
| 2 | Likely rejection / wrong price | `displayPrice` fell back to a hard-coded `"$%.2f"` USD price before products loaded or when offline. The paywall per-week line did the same. Prices were wrong in every non-US storefront. | GameCore/StoreService.swift:153 now returns a neutral "…" placeholder. `pricePerWeek` :169 returns nil without a StoreKit product. No USD literal is left in the UI. |
| 3 | Bug (offline launch) | If the app launched offline, products were never reloaded: prices stayed as placeholders, subscription status used only the fallback, and intro eligibility stayed empty. | `appBecameActive` :114 reloads products and eligibility when they are empty. New `loadProductsIfNeeded()` :126 is called from ShopView `onAppear` (UI/ShopView.swift:85) and VIPView `onAppear` (UI/VIPView.swift:50). |
| 4 | Misleading trial | Intro eligibility was read once at launch. After subscribing or restoring, the paywall could still offer "Try 3 days free". | `refreshIntroEligibility()` is now called after a subscription purchase (StoreService.swift:241) and after restore (:282). |
| 5 | Paid content loss | iCloud merge replaced the whole local save whenever the cloud save had more level progress. Gems, coins or passes just bought on a less-advanced device were wiped. | `SaveStore.shouldAdoptCloud` (GameCore/Persistence.swift:158), used at :59 and :149. The cloud save is adopted only if it already contains every transaction id this device granted. |
| 6 | Policy (docs/01 §16: gems never buy random rewards) | Remote Config gem-priced offers could contain packs. | `StoreService.hasRandomContents` :484. Such offers are rejected in `isEligible` :430 and `buyOfferWithGems` :477. The default RC offers comply. |
| 7 | Copy | `shop.note` said "Prices include taxes", which is false in the US and other storefronts, and "odds before opening". | New key `shop.note_odds` (en + ru) in Resources/Localizable.xcstrings, used at UI/ShopView.swift:162. The old key is unused but kept. |
| 8 | Docs | New APIs | GameCore/API.md Store section: `loadProductsIfNeeded`, the `displayPrice` behaviour, `PackOddsButton`. |

Note on Localizable.xcstrings: I re-serialized the file through a JSON tool, keeping 2-space indent and the `": "` style. As far as I could tell, the original key order was kept. Xcode normalizes the order on its next save anyway.

## Remaining risks (need action)
1. **Placeholders will fail review.** `AppLinks.privacyPolicy` = `https://example.com/...` and `supportEmail` (UI/Bridges.swift:197, :200) must be real before submission, because the paywall and Settings link to them. `ProductID.prefix = "com.bugrestorers."` (Products.swift:67) must match the App Store Connect ids `com.<name>.bugrestorers.*`, or no product loads and the paywall shows no prices.
2. **Grant is not atomic.** `grant()` saves the transaction id first, then grants through several `SaveStore.update` calls. A crash in that window (synchronous, on the main actor, so unlikely) loses the content. A single-update grant would close it.
3. **Cloud merge guard (fix 5) blocks sync in some cases.** When the 300-id trim drops old ids on one device, cloud adoption can stay blocked. That is safe, but cross-device progress stops syncing in that case. The real fix is a field-wise merge.
4. Refunds of consumables are not clawed back (by design). `no_ads` refunds are handled only through `Transaction.updates`, not by re-checking entitlements.
5. If StoreKit returns an empty status list while a local VIP is active, VIP is expired locally as "revoked" (StoreService.swift `refreshSubscriptionStatus`). This is correct for a different Apple ID. Watch for false positives in sandbox.
6. Unverified transactions are left unfinished, so they are re-emitted every launch. This is harmless but noisy.
7. The `Transaction.updates` listener starts after the Remote Config fetch (up to 3 s). It could move to the top of `launch()`. It does not lose transactions.
8. The VIP CTA stays enabled while its price shows "…". Tapping it reloads products and fails with a toast if they are unavailable. Consider disabling the CTA until the price is loaded.
9. Sales are impossible from Russia-resident accounts (docs/06 §1). This is a business risk, not code.
10. Not re-verified here: App Store Connect setup (Grace Period 16 days, intro offer only on yearly, EULA link in the description). It is documented in docs/06 §8.1.
