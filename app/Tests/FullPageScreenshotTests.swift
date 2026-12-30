#if os(iOS)
import PDFKit
import SwiftUI
import Testing

@testable import ONTDesignSystem

/// La fiche entière dans la capture d'écran (#1100).
@MainActor
@Suite("Capture d'une fiche en pleine page")
struct FullPageScreenshotTests {
    private func document(paragraphs count: Int) throws -> PDFDocument {
        let page = ONTListAsPage {
            Section(header: Text(verbatim: "Tête")) {
                ForEach(0..<count, id: \.self) { Text(verbatim: "ligne\($0)fin") }
            }
        }
        let data = try #require(FullPagePDF.data(of: page, width: 390))
        return try #require(PDFDocument(data: data))
    }

    @Test("tout y est, de l'en-tête à la dernière ligne, sur une page à la largeur de l'écran")
    func everythingFitsOnOnePage() throws {
        let document = try document(paragraphs: 80)
        #expect(document.pageCount == 1)
        let page = try #require(document.page(at: 0))
        #expect(page.bounds(for: .mediaBox).width == 390)
        #expect(page.bounds(for: .mediaBox).height > 844)
        let text = try #require(document.string)
        #expect(text.contains("Tête"))
        #expect(text.contains("ligne0fin"))
        #expect(text.contains("ligne79fin"))
    }

    @Test("une fiche plus haute qu'une page de PDF continue sur la suivante")
    func aVeryLongSheetContinues() throws {
        let document = try document(paragraphs: 700)
        #expect(document.pageCount > 1)
        #expect(document.page(at: 0)?.string?.contains("ligne0fin") == true)
        #expect(document.page(at: document.pageCount - 1)?.string?.contains("ligne699fin") == true)
    }
}
#endif
