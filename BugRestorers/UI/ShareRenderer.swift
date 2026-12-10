//
//  ShareRenderer.swift
//  UI
//
//  Share images rendered with ImageRenderer at 1080x1920 (360x640 pt at scale 3):
//  a restored painting with the logo and "I restored ...", and the daily puzzle
//  Wordle-like grid of species per move. Presented with UIActivityViewController.
//

import SwiftUI
import UIKit

@MainActor
enum ShareRenderer {
    static let size = CGSize(width: 360, height: 640)
    static let scale: CGFloat = 3

    static func render<V: View>(_ view: V) -> UIImage? {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = scale
        renderer.isOpaque = true
        return renderer.uiImage
    }

    static func paintingImage(_ p: Painting) -> UIImage? {
        render(PaintingShareCard(painting: p))
    }

    static func dailyImage(moves: Int, par: Int, sequence: [Species], date: String) -> UIImage? {
        render(DailyShareCard(moves: moves, par: par, sequence: sequence, date: date))
    }

    static func sharePainting(_ p: Painting) {
        Analytics.log(.shareTap(content: "painting", itemId: p.id))
        let text = LF("share.painting_text", p.localizedTitle, p.localizedAuthor)
        var items: [Any] = [text]
        if let img = paintingImage(p) { items.insert(img, at: 0) }
        present(items: items, content: "painting")
    }

    static func shareDaily(moves: Int, par: Int, sequence: [Species]) {
        let date = DayKey.key(for: Date())
        Analytics.log(.shareTap(content: "daily", itemId: date))
        let rows = stride(from: 0, to: sequence.count, by: 5).map { i in
            sequence[i..<min(i + 5, sequence.count)].map { String($0.displayName.prefix(1)).uppercased() }.joined(separator: " ")
        }
        let text = LF("share.daily_text", date, moves, par) + "\n" + rows.joined(separator: "\n")
        var items: [Any] = [text]
        if let img = dailyImage(moves: moves, par: par, sequence: sequence, date: date) { items.insert(img, at: 0) }
        present(items: items, content: "daily")
    }

    static func present(items: [Any], content: String) {
        guard let top = CoreUI.topViewController() else { return }
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        vc.popoverPresentationController?.sourceView = top.view
        vc.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
        vc.completionWithItemsHandler = { activity, completed, _, _ in
            let target = activity?.rawValue ?? "none"
            Task { @MainActor in
                if completed { Analytics.log(.shareComplete(content: content, target: target)) }
            }
        }
        top.present(vc, animated: true)
    }
}

// MARK: - Cards

struct PaintingShareCard: View {
    let painting: Painting

    var body: some View {
        ZStack {
            Theme.background
            Theme.vignette
            VStack(spacing: 18) {
                HStack(spacing: 8) {
                    BugShape(species: .ladybug)
                        .frame(width: 34, height: 34)
                    Text(L("app.title"))
                        .font(Theme.heading(24))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundColor(Theme.goldLight)
                }
                .padding(.top, 36)
                Spacer(minLength: 0)
                FramedPainting(painting: painting, frame: 16)
                    .frame(width: 290)
                VStack(spacing: 4) {
                    Text(painting.localizedTitle)
                        .font(Theme.heading(24))
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundColor(Theme.textOnDark)
                        .multilineTextAlignment(.center)
                    Text("\(painting.localizedAuthor), \(String(painting.year))")
                        .font(Theme.font(15, .bold))
                        .foregroundColor(Theme.textOnDarkSoft)
                }
                Spacer(minLength: 0)
                Text(LF("share.restored", painting.localizedTitle))
                    .font(Theme.font(18, .heavy))
                    .foregroundColor(Theme.ink)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Theme.goldGradient))
                HStack(spacing: 4) {
                    ForEach([Species.ant, .longhorn, .bee, .caterpillar, .scarab], id: \.self) { s in
                        BugShape(species: s).frame(width: 30, height: 30)
                    }
                }
                Text(L("app.slogan"))
                    .font(Theme.font(13, .bold))
                    .foregroundColor(Theme.textOnDarkSoft)
                    .padding(.bottom, 30)
            }
            .padding(.horizontal, 20)
        }
    }
}

struct DailyShareCard: View {
    let moves: Int
    let par: Int
    let sequence: [Species]
    let date: String

    var body: some View {
        ZStack {
            Theme.background
            Theme.vignette
            VStack(spacing: 18) {
                HStack(spacing: 8) {
                    BugShape(species: .ladybug).frame(width: 34, height: 34)
                    Text(L("app.title"))
                        .font(Theme.heading(24))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundColor(Theme.goldLight)
                }
                .padding(.top, 40)
                Text(L("daily.title"))
                    .font(Theme.heading(22))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.textOnDark)
                Text(date)
                    .font(Theme.font(16, .bold))
                    .foregroundColor(Theme.textOnDarkSoft)
                Spacer(minLength: 0)
                VStack(spacing: 6) {
                    ForEach(Array(stride(from: 0, to: max(1, sequence.count), by: 5)), id: \.self) { row in
                        HStack(spacing: 6) {
                            ForEach(row..<min(row + 5, sequence.count), id: \.self) { i in
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(sequence[i].tint)
                                    .frame(width: 44, height: 44)
                                    .overlay(BugShape(species: sequence[i]).padding(5))
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
                Text(LF("win.daily_moves", moves, par))
                    .font(Theme.display(22))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundColor(Theme.ink)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(moves <= par ? AnyShapeStyle(Theme.goldGradient) : AnyShapeStyle(Theme.creamGradient)))
                Text(L("app.slogan"))
                    .font(Theme.font(13, .bold))
                    .foregroundColor(Theme.textOnDarkSoft)
                    .padding(.bottom, 30)
            }
        }
    }
}
