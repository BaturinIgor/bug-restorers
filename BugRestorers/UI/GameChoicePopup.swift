//
//  GameChoicePopup.swift
//  UI
//
//  In-game confirm / choice popup (the owner forbids system alerts, confirmation dialogs and menus):
//  the ribbon Popup with a message and BulgeButtonStyle buttons of one fixed width, Cancel at the bottom.
//

import SwiftUI

/// One button of a `GameChoicePopup`.
struct GameChoice: Identifiable {
    let id: String
    let title: String
    var kind: ButtonKind = .primary
    let action: () -> Void
}

/// Game-styled replacement for `.alert` / `.confirmationDialog`: title ribbon, message, a column of equal
/// fixed-width buttons and Cancel (the X and a tap on the dimmed background cancel too).
struct GameChoicePopup: View {
    let title: String
    var message: String? = nil
    let choices: [GameChoice]
    var cancelTitle: String = L("common.cancel")
    let onCancel: () -> Void

    /// One width for every button: the narrowest screen (iPhone SE) still keeps the popup margins.
    private static var buttonWidth: CGFloat {
        min(280, max(200, UIScreen.main.bounds.width - 120))
    }

    var body: some View {
        Popup(title: title, onClose: onCancel) {
            VStack(spacing: 12) {
                if let message, !message.isEmpty {
                    Text(message)
                        .font(Theme.font(16, .semibold))
                        .foregroundColor(Theme.ink)
                        .multilineTextAlignment(.center)
                        .lineLimit(6)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8)
                }
                VStack(spacing: 10) {
                    ForEach(choices) { c in
                        Button {
                            c.action()
                        } label: {
                            Text(c.title)
                                .multilineTextAlignment(.center)
                                .labelLines(c.title, 2, minScale: 0.7)
                        }
                        .buttonStyle(BulgeButtonStyle(kind: c.kind, fullWidth: true, fontSize: 18))
                        .frame(width: Self.buttonWidth)
                    }
                    Button {
                        onCancel()
                    } label: {
                        Text(cancelTitle)
                            .labelLines(cancelTitle, 1, minScale: 0.7)
                    }
                    .buttonStyle(BulgeButtonStyle(kind: .secondary, fullWidth: true, fontSize: 18))
                    .frame(width: Self.buttonWidth)
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity)
        }
    }
}
