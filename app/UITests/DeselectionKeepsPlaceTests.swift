import UIKit
import XCTest

/// **Désélectionner un verset ne déplace pas la page.**
///
/// Le texte sautait en une seule image au départ de la carte des actions,
/// surtout en fin de chapitre (vidéo de Gloire, 25/12/26, #1069). On compare l'écran d'avant et
/// d'après, ligne de pixels par ligne de pixels.
@MainActor
final class DeselectionKeepsPlaceTests: XCTestCase {
    private let app = XCUIApplication.ont()

    override func setUp() {
        continueAfterFailure = true
        app.launch()
    }

    /// Au milieu du chapitre, puis tout en bas, où la page bute sur sa fin.
    func testDeselectingKeepsThePageStill() {
        app.open(URL(string: "ont://read/bereshit/bereshit-17?v=12")!)
        Thread.sleep(forTimeInterval: 6)
        measure("à l'arrivée")
        app.swipeUp(velocity: .slow)
        Thread.sleep(forTimeInterval: 2)
        measure("après un défilement")
        for _ in 0..<10 { app.swipeUp(velocity: .fast) }
        Thread.sleep(forTimeInterval: 2)
        measure("en fin de chapitre")
        XCTAssertGreaterThan(measures, 25, "trop peu d'appuis ont désigné un verset pour conclure")
    }

    private var measures = 0

    private func measure(_ place: String) {
        for height in [0.24, 0.32, 0.40, 0.48, 0.56, 0.64, 0.72] {
            for closesWithTheCross in [true, false] {
                assertPageStays(tappingAt: height, closesWithTheCross: closesWithTheCross, place)
            }
        }
    }

    private func assertPageStays(tappingAt height: Double, closesWithTheCross: Bool, _ place: String) {
        point(height).tap()
        let share = app.buttons["Partager"]
        guard share.waitForExistence(timeout: 2) else {
            print("ONT-SAUT \(place) \(height) : aucun verset")
            return
        }
        Thread.sleep(forTimeInterval: 1.5)

        let before = inkByRow()
        if closesWithTheCross {
            app.buttons["Désélectionner"].firstMatch.tap()
        } else {
            // Le verset choisi s'est posé juste au-dessus de la carte.
            point(0.44).tap()
        }
        guard share.waitForNonExistence(timeout: 2) else {
            print("ONT-SAUT \(place) \(height) : l'appui a étendu la sélection")
            app.buttons["Désélectionner"].firstMatch.tap()
            Thread.sleep(forTimeInterval: 1)
            return
        }
        Thread.sleep(forTimeInterval: 1)

        let shift = shift(from: before, to: inkByRow())
        measures += 1
        print("ONT-SAUT \(place) \(height) \(closesWithTheCross ? "croix" : "appui") : \(shift) px")
        XCTAssertLessThanOrEqual(abs(shift), 2, "la page a bougé de \(shift) px, \(place), \(height)")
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
