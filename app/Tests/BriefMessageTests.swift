import Foundation
import Testing
@testable import ONTDesignSystem

/// Les messages brefs après une action (#1102).
@MainActor
@Suite struct BriefMessageTests {
    private func message(undo: (@MainActor () -> Void)? = nil) -> BriefMessage {
        BriefMessage("Surligné", systemImage: "highlighter", undo: undo)
    }

    @Test("Le délai d'un message remplacé n'emporte pas le suivant")
    func staleDismissIsIgnored() {
        let messages = BriefMessages()
        let first = message(), second = message()
        messages.show(first)
        messages.show(second)
        messages.dismiss(first.id)
        #expect(messages.current?.id == second.id)
    }

    @Test("Annuler défait une fois, et retire le message")
    func undoRunsOnce() {
        let messages = BriefMessages()
        var undone = 0
        messages.show(message { undone += 1 })
        messages.undoCurrent()
        messages.undoCurrent()
        #expect(undone == 1)
        #expect(messages.current == nil)
    }

    @Test("Gros texte et VoiceOver laissent plus de temps")
    func slowerReadersGetLonger() {
        let undoable = message {}
        let standard = undoable.duration(isLargeText: false, isVoiceOverRunning: false)
        #expect(undoable.duration(isLargeText: true, isVoiceOverRunning: false) >= standard * 2)
        #expect(undoable.duration(isLargeText: false, isVoiceOverRunning: true) >= .seconds(15))
        #expect(message().duration(isLargeText: false, isVoiceOverRunning: false) >= .seconds(3))
    }

    @Test("Une feuille prend le message, et le rend à la racine en partant")
    func theFrontHostShowsTheMessage() {
        let messages = BriefMessages()
        let root = UUID(), sheet = UUID()
        messages.attach(root)
        #expect(messages.isInFront(root))
        messages.attach(sheet)
        #expect(messages.isInFront(sheet))
        #expect(!messages.isInFront(root))
        messages.detach(sheet)
        #expect(messages.isInFront(root))
    }

    @Test("Changer de surface ne fait pas redire le message")
    func aMessageIsAnnouncedOnce() {
        let messages = BriefMessages()
        let first = message(), second = message()
        #expect(messages.claimAnnouncement(of: first.id))
        #expect(!messages.claimAnnouncement(of: first.id))
        #expect(messages.claimAnnouncement(of: second.id))
    }
}
