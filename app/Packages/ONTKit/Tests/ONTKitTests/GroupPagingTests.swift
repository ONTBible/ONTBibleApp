import Testing

@testable import ONTKit

@Suite("Glisser d'un groupe de Récents à l'autre")
struct GroupPagingTests {
    private func landing(
        from heading: Int, at position: Double, velocity: Double = 0, count: Int = 3, isAttracted: Bool = false,
        canCreate: Bool = true
    ) -> Int {
        GroupPaging.landing(
            heading: heading, position: position, velocity: velocity, count: count, isAttracted: isAttracted,
            canCreate: canCreate)
    }

    @Test("lâchée sans élan, la page rejoint le groupe le plus proche")
    func aStillReleaseGoesToTheNearest() {
        #expect(landing(from: 0, at: 0.4) == 0)
        #expect(landing(from: 0, at: 0.6) == 1)
    }

    @Test("un lancer emporte la page, même courte")
    func aFlickCarriesAShortSwipe() {
        #expect(landing(from: 0, at: 0.1, velocity: 2) == 1)
        #expect(landing(from: 2, at: 1.9, velocity: -2) == 1)
    }

    @Test("relancée en plein vol, elle avance d'un groupe de plus")
    func aSecondFlickGoesFurther() {
        #expect(landing(from: 1, at: 0.6, velocity: 2) == 2)
    }

    @Test("un lancer vers le premier groupe ne le dépasse pas")
    func theFirstGroupStopsAFlick() {
        #expect(landing(from: 0, at: -0.1, velocity: -5) == 0)
    }

    @Test("après le dernier groupe, il faut tirer franchement pour en créer un")
    func creatingTakesAFrankPull() {
        #expect(landing(from: 2, at: 2.2) == 2)
        #expect(landing(from: 2, at: 2.7) == 2)
        #expect(landing(from: 2, at: 2.75, isAttracted: true) == 3)
        #expect(landing(from: 2, at: 2.5, velocity: 2) == 3)
        #expect(landing(from: 2, at: 2.1, velocity: 9) == 2)
        // Le doigt revient : on renonce.
        #expect(landing(from: 2, at: 2.85, velocity: -2, isAttracted: true) == 2)
    }

    @Test("le cran retient plus longtemps qu'il n'attire")
    func theNotchHoldsOn() {
        #expect(!GroupPaging.isAttracted(at: 0.78, already: false))
        #expect(GroupPaging.isAttracted(at: 0.8, already: false))
        #expect(GroupPaging.isAttracted(at: 0.78, already: true))
        #expect(!GroupPaging.isAttracted(at: 0.76, already: true))
    }

    @Test("arriver lancé sur le dernier groupe n'en crée pas un autre")
    func aFlickToTheLastGroupStopsThere() {
        #expect(landing(from: 1, at: 1.8, velocity: 6) == 2)
    }

    @Test("rien ne se crée quand ce n'est pas permis")
    func creatingCanBeOff() {
        #expect(landing(from: 2, at: 2.9, canCreate: false) == 2)
    }

    @Test("la page part de sa place et de son élan, et se pose sans dépasser")
    func theSpringStartsWhereTheFingerLeft() {
        let spring = PageSpring(from: 0.3, velocity: 1.5, to: 1, duration: 0.5)
        #expect(abs(spring.position(after: 0) - 0.3) < 1e-9)
        #expect(abs(spring.velocity(after: 0) - 1.5) < 1e-9)
        #expect(spring.isAtRest(after: 1.2))
        #expect(!spring.isAtRest(after: 0.1))
        #expect(stride(from: 0, to: 1.2, by: 0.01).allSatisfy { spring.position(after: $0) <= 1.0001 })
    }
}
