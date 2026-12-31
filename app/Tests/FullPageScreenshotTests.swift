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

    /// La limite tombe à un autre endroit du texte à chaque décalage : une
    /// coupure à hauteur fixe trancherait au moins une de ces lignes.
    @Test("la coupure tombe entre deux lignes", arguments: [0, 4, 8, 12, 16, 20])
    func pagesBreakBetweenLines(offset: Int) throws {
        let page = VStack(alignment: .leading, spacing: 4) {
            ForEach(0..<700, id: \.self) { Text(verbatim: "ligne\($0)fin").font(.system(size: 17)) }
        }
        .foregroundStyle(.black)
        .padding(.top, CGFloat(offset))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white)
        let data = try #require(FullPagePDF.data(of: page, width: 390))
        let document = try #require(PDFDocument(data: data))
        #expect(document.pageCount > 1)
        #expect(try lastRowsAreBlank(document.page(at: 0)))
    }

    private func lastRowsAreBlank(_ page: PDFPage?) throws -> Bool {
        let page = try #require(page)
        let bitmap = try #require(
            CGContext(
                data: nil, width: 390, height: 2, bitsPerComponent: 8, bytesPerRow: 390,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        bitmap.setFillColor(gray: 1, alpha: 1)
        bitmap.fill(CGRect(x: 0, y: 0, width: 390, height: 2))
        page.draw(with: .mediaBox, to: bitmap)
        let pixels = try #require(bitmap.data).assumingMemoryBound(to: UInt8.self)
        return (0..<780).allSatisfy { pixels[$0] > 250 }
    }
}
#endif
