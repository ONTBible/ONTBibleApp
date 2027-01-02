import ONTDesignSystem
import ONTKit
import SwiftUI
import Testing
import UIKit

/// Un tableau dans une ḥuqqah ou une fiche : libellé à gauche, réponse à droite (#1263).
@MainActor
struct ProseTableTests {
    private func height(_ rows: [[String]], headers: [String], width: CGFloat, textSize: DynamicTypeSize = .large)
        -> CGFloat
    {
        let table = Block.table(headers: headers.map { [.text($0)] }, rows: rows.map { $0.map { [.text($0)] } })
        let host = UIHostingController(
            rootView: BlocDeFiche(block: table, titresPleins: true)
                .ontTheme(from: .default)
                .dynamicTypeSize(textSize))
        return host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
    }

    private let headers = ["mot", "sens", "emplois"]
    private let short = [["lèvre", "bord", "175"]]

    @Test("sur un téléphone, le libellé et sa réponse tiennent sur une ligne")
    func labelsSitBesideAnswers() {
        #expect(height(short, headers: headers, width: 360) < height(short, headers: headers, width: 200))
    }

    @Test("texte agrandi : les libellés passent au-dessus, et rien ne déborde")
    func enlargedTextStacksTheLabels() {
        let phone = height(short, headers: headers, width: 360, textSize: .accessibility3)
        let wide = height(short, headers: headers, width: 1200, textSize: .accessibility3)
        #expect(phone > wide)
    }

    @Test("une réponse longue garde toutes ses lignes")
    func longAnswersAreNotCut() {
        let long = [["lèvre", String(repeating: "le bord de la mer et du fleuve ", count: 6), "175"]]
        #expect(height(long, headers: headers, width: 360) > height(short, headers: headers, width: 360) + 100)
    }

    @Test("deux colonnes : la réponse se lit seule, sans libellé")
    func twoColumnsHaveNoLabel() {
        let rows = [["lèvre", "bord"]]
        #expect(
            height(rows, headers: ["mot", "un libellé bien trop long pour tenir à gauche"], width: 360)
                == height(rows, headers: ["mot", "sens"], width: 360))
    }
}
