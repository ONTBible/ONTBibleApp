import ONTKit
import SwiftUI
import YouFeature

/// L'annonce d'une session perdue, la même pour les deux racines — iOS et Mac.
extension View {
    func sessionLossAlert(_ account: AccountModel, router: Router) -> some View {
        alert(
            "Votre session a expiré",
            isPresented: Binding(
                get: { account.sessionLossToAnnounce },
                set: { if !$0 { account.acknowledgeSessionLoss() } }
            )
        ) {
            Button("Se reconnecter") { router.tab = .you }
            Button("Plus tard", role: .cancel) {}
        } message: {
            Text(
                "Vos surlignages et vos notes restent sur cet appareil. Reconnectez-vous pour reprendre la synchronisation."
            )
        }
    }
}
