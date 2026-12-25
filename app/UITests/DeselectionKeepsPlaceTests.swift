import UIKit
import XCTest

/// **À la désélection, la page ne saute pas.**
///
/// Elle reste en place, sauf au bas d'un chapitre : la sélection l'a fait monter
/// au-delà de sa fin, et elle y redescend en douceur. Avant le 25/12/26, elle y
/// revenait en une seule image (vidéo de Gloire, #1069).
@MainActor
final class DeselectionKeepsPlaceTests: XCTestCase {
    private let app = XCUIApplication.ont()

    override func setUp() {
        continueAfterFailure = true
        app.launch()
    }

    func testTheMiddleOfAChapterStaysStill() throws {
        open("bereshit/bereshit-17")
        for swipes in [2, 4, 4] {
            for _ in 0..<swipes { app.swipeUp(velocity: .fast) }
            Thread.sleep(forTimeInterval: 2)
            for height in [0.32, 0.44, 0.56] {
                let path = try pathAfterDeselecting(tappingFrom: height)
                XCTAssertLessThanOrEqual(path.map(abs).max() ?? 0, 2, "la page a bougé : \(path)")
            }
        }
    }

    /// Le glissement lui-même se vérifie sur un film : l'outil attend la fin
    /// des animations avant de photographier.
    func testTheEndOfAChapterComesBack() throws {
        // Il finit sur un verset court, sans note en dessous.
        open("toledot-adam-ve-chavah/toledot-adam-ve-chavah-7")
        for _ in 0..<12 { app.swipeUp(velocity: .fast) }
        Thread.sleep(forTimeInterval: 2)
        let before = inkByRow()

        try selectAVerse(from: 0.68)
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertNotEqual(shift(from: before, to: inkByRow()), 0, "la page n'est pas montée : l'épreuve ne mesure rien")

        deselect()
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertLessThanOrEqual(abs(shift(from: before, to: inkByRow())), 2, "la page n'est pas revenue à sa fin")
    }

    /// Sans verset dans le lien : il arriverait déjà choisi.
    private func open(_ chapter: String) {
        app.open(URL(string: "ont://read/\(chapter)")!)
        Thread.sleep(forTimeInterval: 8)
    }

    /// Les décalages successifs de la page pendant la seconde et demie qui suit.
    private func pathAfterDeselecting(tappingFrom height: Double) throws -> [Int] {
        try selectAVerse(from: height)
        Thread.sleep(forTimeInterval: 1.5)
        let before = inkByRow()

        deselect()
        var screens: [[Double]] = []
        let start = Date()
        while Date().timeIntervalSince(start) < 1.5 { screens.append(inkByRow()) }
        let path = screens.map { shift(from: before, to: $0) }
        print("ONT-SAUT \(name) : \(path)")
        return path
    }

    private func deselect() {
        let cross = app.buttons["Désélectionner"].firstMatch.frame
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: cross.midX, dy: cross.midY)).tap()
    }

    /// Un appui peut tomber sur un intraduisible, qui ouvre sa fiche : on la
    /// referme et on essaie plus bas.
    private func selectAVerse(from height: Double) throws {
        for offset in [0, 0.04, -0.04, 0.08, -0.08, 0.12, -0.12] {
            point(height + offset).tap()
            if app.buttons["Partager"].waitForExistence(timeout: 2) { return }
            let close = app.buttons["Fermer"].firstMatch
            if close.exists { close.tap() }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTFail("aucun appui n'a désigné un verset")
    }

    private func point(_ height: Double) -> XCUICoordinate {
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: height))
    }

    /// Les contrastes de chaque ligne de pixels, entre la barre du haut et la
    /// carte des actions.
    private func inkByRow() -> [Double] {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else { return [] }
        let (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: width * height)
        guard let context = CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)
        else { return [] }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let rows = (height * 18 / 100)..<(height * 60 / 100)
        let ink = rows.map { row in
            log1p(stride(from: width / 12, to: width * 11 / 12, by: 2).reduce(0.0) { sum, x in
                let here = row * width + x
                return sum + abs(Double(pixels[here]) - Double(pixels[here + 1]))
            })
        }
        let mean = ink.reduce(0, +) / Double(ink.count)
        return ink.map { $0 - mean }
    }

    /// Le décalage qui superpose le mieux les deux écrans ; positif vers le bas.
    private func shift(from before: [Double], to after: [Double]) -> Int {
        func likeness(_ shift: Int) -> Double {
            let rows = max(0, -shift)..<min(before.count, before.count - shift)
            var (product, a, b) = (0.0, 0.0, 0.0)
            for row in rows {
                product += before[row] * after[row + shift]
                a += before[row] * before[row]
                b += after[row + shift] * after[row + shift]
            }
            return product / (a * b).squareRoot()
        }
        return (-450...450).max { likeness($0) < likeness($1) } ?? 0
    }
}
