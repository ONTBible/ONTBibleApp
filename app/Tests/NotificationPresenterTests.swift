import Foundation
import Testing

@testable import ONT

struct NotificationPresenterTests {
    /// UIKit lève une exception si on le rappelle hors du fil principal :
    /// toucher une notification fermait l'app (20 au 24/12/26).
    @Test func theSystemIsAlwaysCalledBackOnTheMainThread() async {
        let calledBackOnMain = await Task.detached {
            await withCheckedContinuation { continuation in
                NotificationPresenter.follow(nil) {
                    continuation.resume(returning: Thread.isMainThread)
                }
            }
        }.value
        #expect(calledBackOnMain)
    }

    @Test func theTargetIsReadFromTheNotification() throws {
        let bereshit = try #require(URL(string: "ont://read/bereshit"))
        #expect(NotificationTarget(userInfo: ["livre": "bereshit"]) == .book(bereshit))
        #expect(
            NotificationTarget(userInfo: ["action": WorkshopModel.actionDeRelance])
                == .workshopRelaunch)
        #expect(NotificationTarget(userInfo: [:]) == nil)
    }
}
