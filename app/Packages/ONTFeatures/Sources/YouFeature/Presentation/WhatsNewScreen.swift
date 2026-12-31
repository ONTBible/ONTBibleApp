import ONTDesignSystem
import ONTKit
import SwiftUI

/// Les nouveautés d'une version : un symbole, un titre, une phrase.
///
/// Deux portes : par-dessus l'app après une mise à jour, avec « Continuer », et
/// depuis Compte, où c'est la pile qui ramène.
public struct WhatsNewScreen: View {
    @Environment(\.ontTheme) private var theme
    private let spacing = ONTSpacing()

    private let notes: ReleaseNotes
    private let onContinue: (() -> Void)?

    public init(notes: ReleaseNotes, onContinue: (() -> Void)? = nil) {
        self.notes = notes
        self.onContinue = onContinue
    }

    private static let readableWidth: CGFloat = 560

    /// Le texte s'éteint avant le bouton, au lieu de passer dessous.
    private static let fadeHeight: CGFloat = 28

    /// La carte du Mac n'a pas, comme l'iPhone, de zone sûre sous le bouton.
    private static var bottomMargin: CGFloat {
        #if os(macOS)
            ONTSpacing().xl
        #else
            ONTSpacing().s
        #endif
    }

    public var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: spacing.xl) {
                    if onContinue != nil { title }
                    ForEach(notes.highlights) { row($0) }
                    if onContinue == nil { archiveLink }
                }
                .padding(.horizontal, spacing.xl)
                .padding(.top, spacing.l)
                .padding(.bottom, Self.fadeHeight)
                .frame(maxWidth: Self.readableWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, onContinue == nil ? .black : .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: Self.fadeHeight)
                }
                .ignoresSafeArea()
            }
            if let onContinue {
                VStack(spacing: spacing.s) {
                    archiveLink
                    continueButton(onContinue)
                }
                .padding(.horizontal, spacing.xl)
                .padding(.top, spacing.s)
                .padding(.bottom, Self.bottomMargin)
                .frame(maxWidth: Self.readableWidth)
            }
        }
        .ontScreen()
    }

    private var title: some View {
        Text("Les nouveautés de La Bible ONT")
            .font(.custom(ONTFonts.display, size: 34, relativeTo: .largeTitle))
            .foregroundStyle(theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, spacing.xl)
    }

    private func row(_ highlight: ReleaseNotes.Highlight) -> some View {
        VStack(alignment: .leading, spacing: spacing.xs) {
            Image(systemName: highlight.symbol)
                .font(ONTUI.largeTitle)
                .foregroundStyle(theme.accent)
                .accessibilityHidden(true)
                .padding(.bottom, spacing.xs)
            Text(highlight.title)
                .font(ONTUI.title3.weight(.semibold))
                .foregroundStyle(theme.ink)
            Text(highlight.text)
                .font(ONTUI.body)
                .foregroundStyle(ONTColors.inkSoft(theme.mode))
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var archiveLink: some View {
        if let archive = ReleaseNotes.archive() {
            Link(destination: archive) {
                HStack(spacing: spacing.xs) {
                    Text("Toutes les mises à jour")
                    Image(systemName: "arrow.up.forward").accessibilityHidden(true)
                }
                .font(ONTUI.body)
                .foregroundStyle(theme.accent)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.ontPresse)
            .accessibilityIdentifier("whats-new-archive")
        }
    }

    private func continueButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text("Continuer")
                .font(ONTUI.body.weight(.semibold))
                .foregroundStyle(ONTColors.onBrand(theme.mode))
                .padding(.vertical, spacing.s)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(
                    RoundedRectangle(cornerRadius: ONTRadius.sheetButton, style: .continuous)
                        .fill(ONTColors.brandInk(theme.mode)))
                .contentShape(.rect)
        }
        .buttonStyle(.ontPresse)
        .keyboardShortcut(.defaultAction)
        .accessibilityIdentifier("whats-new-continue")
    }
}

extension View {
    /// Présente les nouveautés quand le modèle les montre.
    ///
    /// **Sur iOS, une présentation du système et non un calque** : sous un calque,
    /// VoiceOver lisait encore l'app, et ne voyait des nouveautés qu'une image.
    public func ontWhatsNew(
        _ model: WhatsNewModel, preferences: ReadingPreferences, onClose: @escaping () -> Void
    ) -> some View {
        modifier(WhatsNewPresentation(model: model, preferences: preferences, onClose: onClose))
    }
}

private struct WhatsNewPresentation: ViewModifier {
    @Bindable var model: WhatsNewModel
    let preferences: ReadingPreferences
    let onClose: () -> Void

    func body(content: Content) -> some View {
        #if os(iOS)
            content.fullScreenCover(isPresented: $model.isShown, onDismiss: close) { screen }
        #else
            // La carte se ferme aussi par Échap, la croix et le clic à côté,
            // sans passer par « Continuer ».
            content
                .ontFeuille(presentee: $model.isShown) { screen }
                .onChange(of: model.isShown) { _, isShown in if !isShown { close() } }
        #endif
    }

    private func close() {
        model.close()
        onClose()
    }

    @ViewBuilder private var screen: some View {
        if let notes = model.pending {
            WhatsNewScreen(notes: notes) { model.isShown = false }
                .ontTheme(from: preferences)
        }
    }
}
