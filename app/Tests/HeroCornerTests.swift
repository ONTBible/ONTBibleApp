import ONTDesignSystem
import SwiftUI
import Testing
import UIKit

/// **Un hero a le même arrondi dans une liste groupée et en dehors** (#1163).
///
/// Une liste groupée d'iOS recoupe ses rangées. Le hero de l'onglet Bible y
/// paraissait plus rond que celui du Lexique, avec le même composant et le même
/// jeton : seul le rendu montrait l'écart, donc c'est lui que l'épreuve mesure.
@MainActor
struct HeroCornerTests {
    @Test("le hero a le même coin dans une liste groupée et seul")
    func sameCornerInsideAGroupedList() async throws {
        let hero = ONTHero("Reprendre", sousTitre: "Un chapitre", icone: "arrow.turn.down.right") {}
        let listed = try await missingCorner(of: inGroupedList(hero))
        let alone = try await missingCorner(of: outsideAnyList(hero))
        #expect(isSameCorner(listed, alone), "dans la liste \(listed), seul \(alone)")
    }

    /// Le témoin : avec les 16 points d'avant, l'épreuve doit voir l'écart.
    @Test("un pavé moins arrondi que la liste se fait recouper, et l'épreuve le voit")
    func aSmallerRadiusIsSeen() async throws {
        let block = RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(.black).frame(height: 81)
        let listed = try await missingCorner(of: inGroupedList(block))
        let alone = try await missingCorner(of: outsideAnyList(block))
        #expect(!isSameCorner(listed, alone), "dans la liste \(listed), seul \(alone)")
    }

    private func isSameCorner(_ one: CGFloat, _ other: CGFloat) -> Bool {
        abs(one - other) <= 0.1 * max(one, other)
    }

    private func inGroupedList(_ content: some View) -> some View {
        List {
            Section {
                content
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
        .listStyle(ONTPlacement.listeGroupee)
        .scrollContentBackground(.hidden)
    }

    private func outsideAnyList(_ content: some View) -> some View {
        content.padding(20).frame(maxHeight: .infinity, alignment: .top)
    }

    /// Ce que l'arrondi retire au coin haut gauche, en points carrés.
    private func missingCorner(of view: some View) async throws -> CGFloat {
        let host = UIHostingController(
            rootView: view.background(Color.white).environment(\.colorScheme, .light)
                .ontTheme(from: .default))
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 400)
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(500))

        let scale: CGFloat = 3
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let firstDark = try leadingDarkPixels(in: try #require(image.cgImage))
        let top = try #require(firstDark.firstIndex { $0 != nil }, "le pavé ne se voit pas")
        let corner = firstDark[top..<(top + Int(40 * scale))].compactMap { $0 }
        let edge = try #require(corner.min())
        return CGFloat(corner.reduce(0) { $0 + $1 - edge }) / (scale * scale)
    }

    /// Pour chaque ligne, la colonne du premier pixel sombre.
    private func leadingDarkPixels(in image: CGImage) throws -> [Int?] {
        let (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 255, count: width * height)
        let context = try #require(
            CGContext(
                data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return (0..<height).map { row in
            (0..<width).first { pixels[row * width + $0] < 100 }
        }
    }
}
