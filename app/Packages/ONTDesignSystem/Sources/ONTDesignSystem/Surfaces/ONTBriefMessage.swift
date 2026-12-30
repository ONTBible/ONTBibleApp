import SwiftUI

/// **Un mot bref après une action** — « Copié », « Surligné · Annuler »
/// (#1102, note de Gloire du 30 décembre 2026, devant Instagram).
///
/// Il confirme et s'en va de lui-même. `undo` défait l'action ; sans lui, pas
/// de bouton : le message ne promet que ce qu'il sait faire.
///
/// `ONTBandeau` est autre chose : une annonce qui reste jusqu'à ce qu'on
/// l'écarte.
public struct BriefMessage: Identifiable {
    public let id = UUID()
    public let text: String
    public let systemImage: String
    public let undo: (@MainActor () -> Void)?

    public init(_ text: String, systemImage: String, undo: (@MainActor () -> Void)? = nil) {
        self.text = text
        self.systemImage = systemImage
        self.undo = undo
    }

    /// Le temps de lire, et d'atteindre « Annuler ».
    ///
    /// Le gros texte se lit plus lentement — moins de mots par ligne, souvent
    /// à la loupe — et VoiceOver doit d'abord le dire, puis laisser balayer
    /// jusqu'au bouton. Le même délai pour tous ferait d'« Annuler » un bouton
    /// réservé à ceux qui voient bien.
    public func duration(isLargeText: Bool, isVoiceOverRunning: Bool) -> Duration {
        let reading = 2.5 + Double(text.count) * 0.06
        let reachingUndo = undo == nil ? 0 : 2.0
        let base = max(reading + reachingUndo, 3.5)
        if isVoiceOverRunning, undo != nil { return .seconds(max(base * 2, 15)) }
        return .seconds(isLargeText || isVoiceOverRunning ? base * 2 : base)
    }
}

/// **Le seul endroit d'où un message bref se montre.**
///
///     @Environment(BriefMessages.self) private var messages: BriefMessages?
///     messages?.show(BriefMessage(String(localized: "Copié"), systemImage: "doc.on.doc"))
///
/// Facultatif dans l'environnement : un aperçu ou une feuille qui n'en a pas
/// reste muet au lieu de planter.
///
/// Un seul message à la fois : le nouveau remplace l'ancien, sans file. Une
/// file montrerait « Surligné » après que le lecteur est passé à autre chose,
/// avec un « Annuler » dont il ne saurait plus ce qu'il défait.
@MainActor
@Observable
public final class BriefMessages {
    public private(set) var current: BriefMessage?

    public init() {}

    public func show(_ message: BriefMessage) { current = message }

    /// Ne retire que le message nommé : le délai de l'ancien ne doit pas
    /// emporter celui qui vient de le remplacer.
    public func dismiss(_ id: BriefMessage.ID) {
        if current?.id == id { current = nil }
    }

    public func undoCurrent() {
        guard let message = current else { return }
        current = nil
        message.undo?()
    }
}

extension View {
    /// Pose les messages brefs en haut de cette racine, et les offre à tout ce
    /// qu'elle contient. **Avant** `.ontTheme(…)` : une surimpression posée
    /// au-dessus du thème sortirait en clair sur une app sombre.
    public func ontBriefMessages(_ messages: BriefMessages) -> some View {
        modifier(BriefMessagesHost(messages: messages))
    }
}

private struct BriefMessagesHost: ViewModifier {
    let messages: BriefMessages

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverRunning
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        content
            .environment(messages)
            .overlay(alignment: .top) {
                ZStack(alignment: .top) {
                    if let message = messages.current {
                        BriefMessageCapsule(message: message, messages: messages)
                            .id(message.id)
                            .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    }
                }
                .animation(
                    reduceMotion ? .easeOut(duration: 0.2) : ONTMouvement.arrivee,
                    value: messages.current?.id)
            }
            // Sur le contenu, qui existe toujours : posé sur la capsule, le
            // délai partirait avec elle.
            .task(id: messages.current?.id) {
                guard let message = messages.current else { return }
                announce(message)
                let duration = message.duration(
                    isLargeText: typeSize.isAccessibilitySize, isVoiceOverRunning: isVoiceOverRunning)
                try? await Task.sleep(for: duration)
                if !Task.isCancelled { messages.dismiss(message.id) }
            }
    }

    /// Priorité haute : VoiceOver énonce d'abord le bouton qu'on vient de
    /// toucher, et une annonce ordinaire serait coupée par lui.
    private func announce(_ message: BriefMessage) {
        var text = AttributedString(message.text)
        text.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(text).post()
    }
}

/// La capsule de verre : une icône, un mot, « Annuler ».
struct BriefMessageCapsule: View {
    let message: BriefMessage
    let messages: BriefMessages

    @Environment(\.ontTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 26, style: .continuous) }

    var body: some View {
        // En gros texte, « Annuler » passe dessous : à côté, il coupait le mot
        // qu'il accompagne.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 4))
        layout {
            Label {
                Text(message.text).fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: message.systemImage).accessibilityHidden(true)
            }
            .font(ONTUI.body.weight(.medium))
            .foregroundStyle(theme.ink)
            .padding(.vertical, 12)
            if message.undo != nil {
                Button {
                    messages.undoCurrent()
                } label: {
                    // Pas la clé « Annuler » : elle se traduit par *Cancel*,
                    // renoncer. Ici on défait, *Undo*.
                    Text("Annuler l'action")
                        .font(ONTUI.body.weight(.semibold))
                        .foregroundStyle(ONTColors.brandInk(theme.mode))
                        .padding(.horizontal, typeSize.isAccessibilitySize ? 0 : 10)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.bottom, typeSize.isAccessibilitySize ? 12 : 0)
                .accessibilityIdentifier("brief-message-undo")
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, message.undo == nil || typeSize.isAccessibilitySize ? 18 : 8)
        .modifier(BriefMessageGlass(shape: shape))
        .contentShape(shape)
        .gesture(
            DragGesture(minimumDistance: 10).onEnded { drag in
                if drag.translation.height < 0 { messages.dismiss(message.id) }
            }
        )
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("brief-message")
    }
}

/// Le verre du système, teinté de la surface du thème : sous la capsule passe
/// du texte, et un verre clair laisserait deux textes se mêler.
private struct BriefMessageGlass: ViewModifier {
    let shape: RoundedRectangle
    @Environment(\.ontTheme) private var theme

    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *) {
            content.glassEffect(.regular.tint(theme.surface.opacity(0.7)), in: shape)
        } else {
            content
                .background(theme.surface, in: shape)
                .overlay { shape.stroke(theme.separator) }
                .shadow(color: .black.opacity(theme.mode.isDark ? 0.5 : 0.15), radius: 14, y: 4)
        }
    }
}
