//
//  SupportView.swift
//  UI
//
//  "Write to us" (GameCore/Feedback.swift): pick a topic -> the mail app opens with the subject and a
//  diagnostics block filled in. No mail app -> the address is copied and shown.
//  Opened from Settings and from the "purchase failed" banner (topic preset to purchase).
//

import SwiftUI

struct SupportView: View {
    var preset: SupportTopic? = nil
    var extra: String? = nil
    let onClose: () -> Void
    @State private var copied = false

    var body: some View {
        Popup(title: L("support.title"), onClose: onClose) {
            VStack(spacing: 10) {
                Text(L("support.subtitle"))
                    .font(Theme.font(14, .bold))
                    .foregroundColor(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                ForEach(topics) { t in
                    Button {
                        Haptics.shared.tap()
                        SupportMail.open(topic: t, extra: extra) { ok in
                            if ok { onClose() } else { SupportMail.copyAddress(); withAnimation { copied = true } }
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: t.symbol).frame(width: 26)
                            Text(L(t.titleKey))
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).opacity(0.6)
                        }
                    }
                    .buttonStyle(BulgeButtonStyle(kind: t == preset ? .primary : .secondary, fullWidth: true, fontSize: 16))
                }
                if copied {
                    VStack(spacing: 4) {
                        Text(L("support.copied"))
                            .font(Theme.font(13, .bold))
                            .foregroundColor(Theme.green)
                        Text(AppLinks.supportEmail)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundColor(Theme.ink)
                            .textSelection(.enabled)
                    }
                    .transition(.opacity)
                }
            }
        }
        .onAppear { Analytics.screen("support") }
    }

    /// The preset topic first.
    private var topics: [SupportTopic] {
        guard let preset else { return SupportTopic.allCases }
        return [preset] + SupportTopic.allCases.filter { $0 != preset }
    }
}

/// "The purchase didn't go through" banner with a shortcut to support (topic: purchase). Hides after 8 s.
struct PurchaseFailBanner: View {
    let failure: PurchaseFailure

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(Theme.accent)
            Text(L("support.purchase_failed"))
                .font(Theme.font(14, .bold))
                .foregroundColor(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(L("support.write")) {
                StoreService.shared.lastFailure = nil
                AppRouter.shared.push(.support(.purchase))
            }
            .font(Theme.font(14, .heavy))
            .foregroundColor(Theme.accentDark)
            Button {
                StoreService.shared.lastFailure = nil
            } label: {
                Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundColor(Theme.inkSoft)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.cream))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.accent, lineWidth: 2))
        .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
        .padding(.horizontal, 16)
        .padding(.top, 54)
        .onAppear {
            Analytics.send(name: "purchase_fail_banner", params: ["product": failure.product.rawValue, "reason": failure.reason])
            let at = failure.at
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                if StoreService.shared.lastFailure?.at == at { withAnimation { StoreService.shared.lastFailure = nil } }
            }
        }
    }
}
