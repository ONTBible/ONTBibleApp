import ONTDesignSystem
import ONTKit
import SwiftUI
import Testing
import UIKit
import Vision

/// L'explication d'une lettre se lit jusqu'au bout (#1131).
///
/// Dans une rangée de liste, la grille « signe, explication » recevait une
/// hauteur trop courte et coupait la phrase d'un « … ». `ImageRenderer` ne le
/// voit pas — il faut la vraie `List` —, donc l'épreuve pose une fenêtre et lit
/// l'image.
@MainActor
struct LetterExplanationsTests {
    private let letters: Block = .list(
        ordered: false,
        items: [
            [
                .emphasis([.text("kh")]), .text(" : le "), .emphasis([.text("ch")]),
                .text(" de l'allemand "), .emphasis([.text("Bach")]),
                .text(" : l'air frotte contre le fond du palais."),
            ],
            [.emphasis([.text("ou")]), .text(" : comme dans « loup ».")],
            [
                .emphasis([.text("th")]), .text(" : le "), .emphasis([.text("th")]),
                .text(" de l'anglais "), .emphasis([.text("think")]),
                .text(" : le bout de la langue touche les dents, et l'air passe."),
            ],
        ])

    @Test(
        "chaque explication garde sa fin, à toutes les tailles",
        arguments: [DynamicTypeSize.large, .accessibility1, .accessibility5])
    func everyExplanationKeepsItsEnd(size: DynamicTypeSize) async throws {
        let read = try await textOnScreen(at: size)
        #expect(read.contains("allemand"), "un mot coupé — lu : \(read)")
        #expect(read.contains("palais"), "lu : \(read)")
        #expect(read.contains("passe"), "lu : \(read)")
        #expect(!read.contains("…") && !read.contains("..."), "lu : \(read)")
    }

    private func textOnScreen(at size: DynamicTypeSize) async throws -> String {
        let host = UIHostingController(
            rootView: List {
                BlocDeFiche(block: letters).listRowSeparator(.hidden)
            }
            // `from:` et non un thème tout fait : c'est lui qui suit la taille.
            .ontTheme(from: .default)
            .dynamicTypeSize(size))
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 2400)
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(500))

        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["fr"]
        try VNImageRequestHandler(cgImage: try #require(image.cgImage)).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: " ")
    }
}
