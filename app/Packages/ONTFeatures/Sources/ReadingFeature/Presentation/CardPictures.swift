#if os(iOS)
    import ImageIO
    import ONTKit
    import SwiftUI
    import UIKit
    import UniformTypeIdentifiers

    /// La page d'une carte, photographiée là où le lecteur en était.
    struct PagePicture {
        let image: UIImage
        /// Ce que la carte coupe en haut de l'image, en part de sa largeur ;
        /// la page ouverte le montre.
        let headroomShare: CGFloat
    }

    /// **Les photos des cartes de Récents** (#1274) : une par carte, sur le
    /// disque parmi les caches, et en petit dans la mémoire.
    ///
    /// Une photo périmée reste affichée jusqu'à ce que la neuve soit prise.
    @MainActor
    @Observable
    final class CardPictures {
        private struct Record: Codable, Equatable {
            /// Ce qui a été photographié : le passage, la place, et tout ce
            /// qui change l'aspect d'une page.
            var subject: String
            var headroomShare: Double
        }

        /// Ce que les cartes montrent : la photo sans la place de la barre.
        private(set) var faces: [UUID: UIImage] = [:]
        @ObservationIgnored private var records: [UUID: Record] = [:]
        @ObservationIgnored private let folder: URL

        /// Trois pixels par point sur la plus large des cartes d'iPhone.
        private nonisolated static let faceWidth: CGFloat = 560

        init(folder: URL = .cachesDirectory.appending(path: "RecentCards", directoryHint: .isDirectory)) {
            self.folder = folder
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if let data = try? Data(contentsOf: index),
                let saved = try? JSONDecoder().decode([UUID: Record].self, from: data)
            {
                records = saved
            }
        }

        private var index: URL { folder.appending(path: "index.json") }
        private func file(_ tab: UUID) -> URL { folder.appending(path: "\(tab.uuidString).jpg") }

        func isCurrent(_ tab: UUID, subject: String) -> Bool { records[tab]?.subject == subject }

        /// Remet en mémoire les photos déjà prises de ces cartes, et oublie
        /// celles des groupes éloignés.
        func load(_ tabs: [UUID]) async {
            faces = faces.filter { tabs.contains($0.key) }
            for tab in tabs where faces[tab] == nil {
                guard let record = records[tab] else { continue }
                let url = file(tab)
                let small = await Task.detached(priority: .userInitiated) {
                    Self.decode(url, width: Self.faceWidth)
                }.value
                guard !Task.isCancelled else { return }
                if let small, records[tab] == record {
                    faces[tab] = Self.face(of: small, headroomShare: record.headroomShare)
                }
            }
        }

        /// La photo entière, pour la carte qui s'ouvre.
        func fullSize(_ tab: UUID) -> PagePicture? {
            guard let record = records[tab], let image = UIImage(contentsOfFile: file(tab).path) else { return nil }
            return PagePicture(image: image, headroomShare: record.headroomShare)
        }

        func keep(_ picture: PagePicture, for tab: UUID, subject: String) {
            guard let data = picture.image.jpegData(compressionQuality: 0.85),
                (try? data.write(to: file(tab), options: .atomic)) != nil
            else { return }
            records[tab] = Record(subject: subject, headroomShare: picture.headroomShare)
            faces[tab] = Self.face(of: picture.image, headroomShare: picture.headroomShare)
            saveIndex()
        }

        /// Les cartes fermées n'ont plus besoin de leur photo.
        func forget(allBut tabs: Set<UUID>) {
            let closed = records.keys.filter { !tabs.contains($0) }
            guard !closed.isEmpty else { return }
            for tab in closed {
                records[tab] = nil
                faces[tab] = nil
                try? FileManager.default.removeItem(at: file(tab))
            }
            saveIndex()
        }

        private func saveIndex() {
            try? JSONEncoder().encode(records).write(to: index, options: .atomic)
        }

        private nonisolated static func decode(_ url: URL, width: CGFloat) -> UIImage? {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                let pixelsWide = properties[kCGImagePropertyPixelWidth] as? CGFloat,
                let pixelsHigh = properties[kCGImagePropertyPixelHeight] as? CGFloat
            else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: max(pixelsWide, pixelsHigh) * min(1, width / pixelsWide),
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map(UIImage.init(cgImage:))
        }

        /// Ce qu'une carte montre de la page, à sa taille.
        private static func face(of image: UIImage, headroomShare: CGFloat) -> UIImage {
            let size = CGSize(width: faceWidth, height: faceWidth / TabCard.pageRatio)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            return UIGraphicsImageRenderer(size: size, format: format).image { _ in
                let height = faceWidth * image.size.height / max(image.size.width, 1)
                image.draw(in: CGRect(x: 0, y: -headroomShare * faceWidth, width: faceWidth, height: height))
            }
        }
    }

    /// **Photographie une page hors de la vue** : la vraie page de lecture, à
    /// sa place, glissée sous l'app le temps de se poser.
    @MainActor
    enum PagePhotographer {
        /// Assez pour une carte qui grandit jusqu'à l'écran : la vraie page
        /// prend le relais avant la fin.
        private static let scale: CGFloat = 2
        private static let tabBarHeight: CGFloat = 49
        /// Ce qui reste au-dessus de la première ligne d'une carte.
        private static let breath: CGFloat = 10
        /// Hors du téléphone, une carte montre la page d'un iPhone : à la
        /// largeur d'un iPad, son texte serait illisible.
        private static let cardPageWidth: CGFloat = 402
        /// Le numéro de la façon de photographier : l'augmenter fait reprendre
        /// toutes les photos. 2, le 1/01/27 : toujours debout (#1299). 3, le
        /// même jour : de gauche à droite, même en hébreu (#1316).
        static let edition = 3

        /// **Un téléphone couché ne photographie pas** : la page en largeur,
        /// tassée dans une carte en hauteur, était minuscule et coupée.
        private static func isUpright(_ window: UIWindow) -> Bool {
            window.traitCollection.userInterfaceIdiom != .phone || window.bounds.height > window.bounds.width
        }

        static func pageWidth(in window: UIWindow) -> CGFloat {
            window.traitCollection.userInterfaceIdiom == .phone ? window.bounds.width : cardPageWidth
        }

        /// - Parameter page: la page, qui dit par `arrival` qu'elle est posée.
        static func picture(
            of page: some View, arrival: CoveredArrival, paper: Color, in window: UIWindow
        ) async -> PagePicture? {
            guard isUpright(window) else { return nil }
            let controller = UINavigationController(rootViewController: UIHostingController(rootView: page))
            controller.overrideUserInterfaceStyle = window.traitCollection.userInterfaceStyle
            controller.view.frame = CGRect(x: 0, y: 0, width: pageWidth(in: window), height: window.bounds.height)
            controller.view.isUserInteractionEnabled = false
            controller.view.accessibilityElementsHidden = true
            window.insertSubview(controller.view, at: 0)
            defer {
                arrival.revealed()
                controller.view.removeFromSuperview()
            }
            // Un téléphone a une barre d'onglets : la fin d'une page s'arrête
            // au-dessus.
            controller.additionalSafeAreaInsets.bottom = tabBarHeight
            controller.view.layoutIfNeeded()
            await arrival.untilSettled(by: .now + .seconds(2))
            // La position visée n'est peinte qu'à l'image d'après.
            try? await Task.sleep(for: .milliseconds(34))
            guard !Task.isCancelled, isUpright(window), let scroll = scrollView(in: controller.view) else { return nil }

            let size = controller.view.bounds.size
            let format = UIGraphicsImageRendererFormat()
            format.scale = scale
            format.opaque = true
            let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                UIColor(paper).resolvedColor(with: controller.traitCollection).setFill()
                context.fill(CGRect(origin: .zero, size: size))
                let origin = scroll.convert(scroll.bounds.origin, to: controller.view)
                context.cgContext.translateBy(x: origin.x - scroll.bounds.minX, y: origin.y - scroll.bounds.minY)
                scroll.layer.render(in: context.cgContext)
            }
            let pageStart = scroll.adjustedContentInset.top - breath
            // La carte se centre sur ce qu'on lisait ; au début d'une page,
            // elle en montre le titre.
            let halfCard = size.width / TabCard.pageRatio / 2
            let cardStart = arrival.focus.map { max(pageStart, CGFloat($0) - halfCard) } ?? pageStart
            return PagePicture(image: image, headroomShare: max(0, cardStart) / size.width)
        }

        private static func scrollView(in view: UIView) -> UIScrollView? {
            if let scroll = view as? UIScrollView { return scroll }
            return view.subviews.lazy.compactMap(scrollView).first
        }
    }
#endif
