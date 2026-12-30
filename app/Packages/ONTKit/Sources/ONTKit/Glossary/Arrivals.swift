import Foundation

/// **Quand chaque texte est arrivé chez ce lecteur.**
///
/// Le mois d'une nouveauté est propre à chacun (Gloire, 30/12/26) : il part du
/// jour où elle arrive sur l'appareil, pas d'une date de parution. Une fiche
/// parue il y a trois mois est nouvelle pour qui rouvre l'app aujourd'hui.
public struct Arrivals: Codable, Equatable, Sendable {
    /// Une app fraîchement installée télécharge le corpus dans ses premières
    /// minutes : rien de ce qui arrive alors n'est une nouveauté.
    private static let settlingTime: TimeInterval = 3600

    private let startedAt: Date
    private var known: [String: Set<String>] = [:]
    private var recent: [String: Date] = [:]

    public init(startedAt: Date) { self.startedAt = startedAt }

    /// Note ce qui est présent. Le premier relevé d'un rayon ne rend rien
    /// nouveau, même vide : c'est lui qui dit ce que le lecteur avait déjà.
    public mutating func record(_ present: [String], on shelf: String, at now: Date) {
        let isFirstLook = known[shelf] == nil || now < startedAt + Self.settlingTime
        let arrived = Set(present).subtracting(known[shelf] ?? [])
        known[shelf, default: []].formUnion(arrived)
        if !isFirstLook { for id in arrived { recent[id] = now } }
        recent = recent.filter { Self.isRecent($0.value, at: now) }
    }

    public func new(at now: Date) -> Set<String> {
        Set(recent.filter { Self.isRecent($0.value, at: now) }.keys)
    }

    private static func isRecent(_ arrival: Date, at now: Date) -> Bool {
        guard let end = Calendar.current.date(byAdding: .month, value: 1, to: arrival) else { return false }
        return now < end
    }
}

public protocol ArrivalsRepository: Sendable {
    func load() -> Arrivals?
    func save(_ arrivals: Arrivals)
}

extension ArrivalsRepository {
    /// Relève les rayons, garde le relevé, et rend ce qui est nouveau.
    public func newAfterRecording(_ shelves: [String: [String]], at now: Date) -> Set<String> {
        let before = load()
        var arrivals = before ?? Arrivals(startedAt: now)
        for (shelf, present) in shelves { arrivals.record(present, on: shelf, at: now) }
        if arrivals != before { save(arrivals) }
        return arrivals.new(at: now)
    }
}

/// Aucune mémoire : rien n'est jamais nouveau.
public struct NoArrivals: ArrivalsRepository {
    public init() {}
    public func load() -> Arrivals? { nil }
    public func save(_ arrivals: Arrivals) {}
}
