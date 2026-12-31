import Foundation
import ONTKit

#if os(iOS)
    import UIKit
#else
    import AppKit
#endif

/// Les apps des Bibles externes, telles que cet appareil les a.
@MainActor
public enum ExternalBibleApps {
    public static func isInstalled(_ bible: ExternalBible) -> Bool {
        #if os(iOS)
            UIApplication.shared.canOpenURL(bible.installationProbe)
        #else
            macApplication(of: bible) != nil
        #endif
    }

    /// Ouvre une adresse de `bible` : dans son app si elle est là, sinon sur
    /// son site.
    public static func open(_ url: URL, in bible: ExternalBible) {
        #if os(iOS)
            // Un lien universel : iOS choisit l'app installée de lui-même.
            UIApplication.shared.open(url)
        #else
            // L'app est nommée : macOS pourrait sinon préférer le navigateur,
            // et le site de Bible Strong n'a pas de page de verset (#1145).
            guard let application = macApplication(of: bible) else {
                NSWorkspace.shared.open(url)
                return
            }
            NSWorkspace.shared.open(
                [url], withApplicationAt: application, configuration: NSWorkspace.OpenConfiguration())
        #endif
    }

    #if !os(iOS)
        /// L'app d'iPad, qu'un Mac à puce Apple peut avoir installée.
        private static func macApplication(of bible: ExternalBible) -> URL? {
            NSWorkspace.shared.urlForApplication(toOpen: bible.installationProbe)
        }
    #endif
}
