import SwiftUI
import UIKit

struct AppBackground<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ZStack {
            ArboreDesign.Colors.background.ignoresSafeArea()
            content
        }
    }
}

struct AppHeader: View {
    let title: String
    var subtitle: String?
    var actionSystemImage: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: ArboreDesign.Spacing.md) {
            VStack(alignment: .leading, spacing: ArboreDesign.Spacing.xs) {
                Text(title)
                    .font(ArboreDesign.Typography.pageTitle)
                    .accessibilityAddTraits(.isHeader)
                    .foregroundColor(ArboreDesign.Colors.textPrimary)

                if let subtitle {
                    Text(subtitle)
                        .font(ArboreDesign.Typography.bodySmall)
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: ArboreDesign.Spacing.sm)

            if let actionSystemImage, let action {
                // Un seul bouton rond d'en-tête dans l'app : 42 pt, fond
                // `card`, filet `border` de 1 pt. Il y en avait deux formes —
                // celle-ci sur fond `softSurface` et sans filet, celle de la
                // page Jardin avec filet — pour le même rôle.
                Button(action: action) {
                    Image(systemName: actionSystemImage)
                        .font(ArboreFont.scaled(size: 16, weight: .bold))
                        .foregroundColor(ArboreDesign.Colors.textPrimary)
                        .frame(width: 42, height: 42)
                        .background(ArboreDesign.Colors.card)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(ArboreDesign.Colors.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, ArboreDesign.Spacing.screenHorizontal)
        .padding(.vertical, ArboreDesign.Spacing.md)
    }
}

enum AppButtonVariant {
    case primary
    case secondary
    case ghost
    case danger
}

struct AppButtonStyle: ButtonStyle {
    var variant: AppButtonVariant = .primary
    var isEnabled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(ArboreDesign.Typography.button)
            .foregroundColor(foregroundColor)
            // Hauteur minimale et non fixe : aux tailles Accessibilité, le
            // libellé passe à la ligne au lieu de finir en « Se déconne… »
            // (vérification d'affichage du 21/12). Au réglage habituel, il
            // tient sur une ligne et le bouton garde sa hauteur.
            .multilineTextAlignment(.center)
            .padding(.horizontal, ArboreDesign.Spacing.md)
            .padding(.vertical, ArboreDesign.Spacing.sm)
            .frame(maxWidth: .infinity)
            .frame(minHeight: height)
            .background(backgroundColor)
            .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous)
                    .stroke(borderColor, lineWidth: variant == .ghost ? 1 : 0)
            )
            .opacity(isEnabled ? (configuration.isPressed ? 0.86 : 1) : 0.48)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }

    private var height: CGFloat {
        variant == .ghost ? 48 : 52
    }

    private var foregroundColor: Color {
        switch variant {
        case .primary, .danger:
            return .white
        case .secondary, .ghost:
            return ArboreDesign.Colors.primaryGreen
        }
    }

    private var backgroundColor: Color {
        guard isEnabled else { return ArboreDesign.Colors.softSurface }

        switch variant {
        case .primary:
            return ArboreDesign.Colors.primaryButton
        case .secondary:
            return ArboreDesign.Colors.softSurface
        case .ghost:
            return .clear
        case .danger:
            return ArboreDesign.Colors.dangerFill
        }
    }

    private var borderColor: Color {
        variant == .ghost ? ArboreDesign.Colors.border : .clear
    }
}

extension ButtonStyle where Self == AppButtonStyle {
    static var arborePrimary: AppButtonStyle { AppButtonStyle(variant: .primary) }
    static var arboreSecondary: AppButtonStyle { AppButtonStyle(variant: .secondary) }
    static var arboreGhost: AppButtonStyle { AppButtonStyle(variant: .ghost) }
    static var arboreDanger: AppButtonStyle { AppButtonStyle(variant: .danger) }
}

struct AppTextField: View {
    @Binding var text: String
    let placeholder: String
    var systemImage: String?
    var isSecure = false
    var keyboardType: UIKeyboardType = .default

    @State private var isPasswordVisible = false
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: ArboreDesign.Spacing.sm) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(ArboreFont.scaled(size: 17, weight: .semibold))
                    .foregroundColor(isFocused ? ArboreDesign.Colors.primaryGreen : ArboreDesign.Colors.textSecondary)
                    .frame(width: 22)
            }

            ZStack(alignment: .leading) {
                if text.isEmpty {
                    Text(placeholder)
                        .font(ArboreDesign.Typography.body)
                        .foregroundColor(ArboreDesign.Colors.placeholder)
                }

                field
                    .font(ArboreDesign.Typography.body)
                    .foregroundColor(ArboreDesign.Colors.textPrimary)
                    .keyboardType(keyboardType)
                    .focused($isFocused)
                    .tint(ArboreDesign.Colors.primaryGreen)
            }

            if isSecure {
                PasswordVisibilityButton(isVisible: $isPasswordVisible)
            }
        }
        .frame(height: 50)
        .padding(.horizontal, ArboreDesign.Spacing.md)
        .background(ArboreDesign.Colors.card)
        .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous)
                .stroke(isFocused ? ArboreDesign.Colors.primaryGreen : ArboreDesign.Colors.fieldBorder, lineWidth: isFocused ? 1.5 : 1)
        )
    }

    @ViewBuilder
    private var field: some View {
        if isSecure && !isPasswordVisible {
            SecureField("", text: $text)
        } else {
            TextField("", text: $text)
        }
    }
}

struct AppCard<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(ArboreDesign.Spacing.cardPadding)
            .background(ArboreDesign.Colors.card)
            .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous)
                    .stroke(ArboreDesign.Colors.border, lineWidth: 1)
            )
            .shadow(color: ArboreDesign.Colors.shadow, radius: 10, x: 0, y: 4)
    }
}

struct FilterChip: View {
    let title: String
    var systemImage: String?
    var isSelected = false

    var body: some View {
        HStack(spacing: ArboreDesign.Spacing.xs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(ArboreFont.scaled(size: 12, weight: .semibold))
            }

            Text(title)
                .font(ArboreFont.scaled(size: 13, weight: .semibold))
        }
        .foregroundColor(isSelected ? .white : ArboreDesign.Colors.primaryGreen)
        .padding(.horizontal, ArboreDesign.Spacing.sm)
        .frame(height: 34)
        .background(isSelected ? ArboreDesign.Colors.primaryGreen : ArboreDesign.Colors.softSurface)
        .clipShape(Capsule())
    }
}

struct SettingsRow: View {
    let systemImage: String
    let title: String
    var subtitle: String?
    var tint: Color = ArboreDesign.Colors.primaryGreen
    /// Icône de la direction artistique v2. Quand elle est fournie, elle
    /// remplace l'ensemble « symbole SF + pastille teintée » : l'icône porte
    /// déjà ses couleurs, la pastille ferait un fond dans un fond.
    var icon: String?

    var body: some View {
        HStack(spacing: ArboreDesign.Spacing.sm) {
            if let icon {
                ArboreIcon(icon, size: 42)
            } else {
                Image(systemName: systemImage)
                    .font(ArboreFont.icon(systemImage, size: 18, weight: .semibold, inside: 42))
                    .foregroundColor(tint)
                    .frame(width: 42, height: 42)
                    .background(tint.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(ArboreDesign.Typography.cardTitle)
                    .foregroundColor(ArboreDesign.Colors.textPrimary)

                if let subtitle {
                    Text(subtitle)
                        .font(ArboreDesign.Typography.caption)
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .lineLimit(2)
                }
            }

            Spacer()

            Image(systemName: ArboreDesign.Icons.chevron)
                .font(ArboreFont.scaled(size: 13, weight: .semibold))
                .foregroundColor(ArboreDesign.Colors.textSecondary)
        }
        .padding(ArboreDesign.Spacing.md)
        .background(ArboreDesign.Colors.card)
        .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous)
                .stroke(ArboreDesign.Colors.border, lineWidth: 1)
        )
    }
}

extension SettingsRow {
    /// Ligne portant une icône de la DA v2.
    init(icon: String, title: String, subtitle: String? = nil) {
        self.init(systemImage: "", title: title, subtitle: subtitle, icon: icon)
    }
}

struct SectionTitle: View {
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(ArboreDesign.Typography.sectionTitle)
                .accessibilityAddTraits(.isHeader)
                .foregroundColor(ArboreDesign.Colors.textPrimary)

            Spacer()

            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(ArboreFont.scaled(size: 13, weight: .semibold))
                    .foregroundColor(ArboreDesign.Colors.primaryGreen)
            }
        }
    }
}

struct EmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String
    var buttonTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: ArboreDesign.Spacing.md) {
            Image(systemName: systemImage)
                .font(ArboreFont.icon(systemImage, size: 34, weight: .semibold, inside: 64))
                .foregroundColor(ArboreDesign.Colors.primaryGreen)
                .frame(width: 64, height: 64)
                .background(ArboreDesign.Colors.softSurface)
                .clipShape(Circle())

            VStack(spacing: ArboreDesign.Spacing.xs) {
                Text(title)
                    .font(ArboreDesign.Typography.sectionTitle)
                    .foregroundColor(ArboreDesign.Colors.textPrimary)

                Text(message)
                    .font(ArboreDesign.Typography.bodySmall)
                    .foregroundColor(ArboreDesign.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }

            if let buttonTitle, let action {
                Button(buttonTitle, action: action)
                    .buttonStyle(.arborePrimary)
            }
        }
        .padding(ArboreDesign.Spacing.xl)
        .frame(maxWidth: .infinity)
    }
}

struct LoadingView: View {
    var title = "Chargement..."

    var body: some View {
        VStack(spacing: ArboreDesign.Spacing.sm) {
            ProgressView()
                .tint(ArboreDesign.Colors.primaryGreen)

            Text(title)
                .font(ArboreDesign.Typography.bodySmall)
                .foregroundColor(ArboreDesign.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(ArboreDesign.Spacing.xl)
    }
}

struct SettingsPage<Content: View>: View {
    let title: String
    var contentSpacing: CGFloat = ArboreDesign.Spacing.xl
    /// Interdit les deux sorties de l'écran — le balayage de bord et la flèche
    /// — le temps d'une opération qu'on ne doit pas quitter en route.
    ///
    /// Porté par le gabarit et non par l'écran : il n'y a qu'un installateur de
    /// geste, celui d'ici. Un second, posé par-dessus, prendrait le délégué au
    /// premier et c'est le dernier affiché qui déciderait.
    var exitLocked: Bool = false
    private let content: Content

    @Environment(\.dismiss) private var dismiss

    init(
        title: String,
        contentSpacing: CGFloat = ArboreDesign.Spacing.xl,
        exitLocked: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.contentSpacing = contentSpacing
        self.exitLocked = exitLocked
        self.content = content()
    }

    var body: some View {
        AppBackground {
            VStack(spacing: 0) {
                SettingsTopBar(title: title, exitLocked: exitLocked) {
                    dismiss()
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: contentSpacing) {
                        content
                    }
                    .padding(.horizontal, ArboreDesign.Spacing.screenHorizontal)
                    .padding(.top, ArboreDesign.Spacing.lg)
                    .padding(.bottom, ArboreDesign.Spacing.xxl)
                }
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .swipeBackEnabled(!exitLocked)
    }
}

extension EnvironmentValues {
    /// Vrai quand un écran de réglages est poussé dans une pile de navigation
    /// (depuis le Profil) plutôt que présenté par-dessus (depuis la connexion,
    /// par exemple). Sa barre montre alors une flèche retour, pas une croix.
    @Entry var settingsPageIsPushed = false
}

struct SettingsTopBar: View {
    let title: String
    /// Grise la sortie pendant une opération qu'on ne doit pas quitter en
    /// route. Le balayage de bord est refusé en même temps, par `SettingsPage` :
    /// laisser l'un des deux ouvert ne protégerait rien.
    var exitLocked: Bool = false
    let dismissAction: () -> Void

    @Environment(\.settingsPageIsPushed) private var isPushed

    var body: some View {
        HStack {
            Button(action: dismissAction) {
                Image(systemName: isPushed ? "chevron.left" : "xmark")
                    .font(ArboreFont.icon(isPushed ? "chevron.left" : "xmark", size: 16, weight: .bold, inside: 42))
                    .foregroundColor(ArboreDesign.Colors.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(ArboreDesign.Colors.card)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(ArboreDesign.Colors.border, lineWidth: 1))
                    .zoneDeToucherMinimale()
            }
            .buttonStyle(.plain)
            .placeDuDessin(42)
            .disabled(exitLocked)
            .opacity(exitLocked ? 0.4 : 1)
            .accessibilityLabel(L10n.t(isPushed ? "COMMON_BACK" : "COMMON_CLOSE"))

            Spacer()

            Text(title)
                .font(ArboreDesign.Typography.cardTitle)
                .foregroundColor(ArboreDesign.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Spacer()

            Color.clear
                .frame(width: 38, height: 38)
        }
        .padding(.horizontal, ArboreDesign.Spacing.screenHorizontal)
        .frame(height: 58)
        .background(ArboreDesign.Colors.background)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(ArboreDesign.Colors.border)
                .frame(height: 1)
        }
    }
}

struct SettingsIntroCard: View {
    let systemImage: String
    let title: String
    let message: String
    var tint: Color = ArboreDesign.Colors.primaryGreen

    var body: some View {
        AppCard {
            HStack(alignment: .top, spacing: ArboreDesign.Spacing.md) {
                SettingsIconBadge(systemImage: systemImage, tint: tint, size: 48)

                VStack(alignment: .leading, spacing: ArboreDesign.Spacing.xs) {
                    Text(title)
                        .font(ArboreDesign.Typography.sectionTitle)
                        .foregroundColor(ArboreDesign.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(message)
                        .font(ArboreDesign.Typography.bodySmall)
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
        }
    }
}

struct SettingsSectionCard<Content: View>: View {
    let title: String
    var systemImage: String?
    var tint: Color = ArboreDesign.Colors.primaryGreen
    private let content: Content

    init(
        title: String,
        systemImage: String? = nil,
        tint: Color = ArboreDesign.Colors.primaryGreen,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.content = content()
    }

    var body: some View {
        AppCard {
            VStack(alignment: .leading, spacing: ArboreDesign.Spacing.md) {
                HStack(spacing: ArboreDesign.Spacing.sm) {
                    if let systemImage {
                        SettingsIconBadge(systemImage: systemImage, tint: tint, size: 34)
                    }

                    Text(title)
                        .font(ArboreDesign.Typography.cardTitle)
                        .foregroundColor(ArboreDesign.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 0)
                }

                content
            }
        }
    }
}

struct SettingsIconBadge: View {
    let systemImage: String
    var tint: Color = ArboreDesign.Colors.primaryGreen
    var size: CGFloat = 42
    /// Icône de la DA v2 : remplace le symbole et sa pastille.
    var icon: String?

    var body: some View {
        if let icon {
            // Déjà masquée de l'accessibilité par `ArboreIcon`.
            ArboreIcon(icon, size: size)
        } else {
            Image(systemName: systemImage)
                // Plafonné pour rester entier dans la pastille en AX5 (A35) :
                // la goutte de la carte « Arroser » de Soins y était rognée.
                .font(ArboreFont.icon(systemImage, size: size <= 36 ? 15 : 18, weight: .semibold, inside: size))
                .foregroundColor(tint)
                .frame(width: size, height: size)
                .background(tint.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: min(ArboreDesign.Radius.medium, size / 3), style: .continuous))
                // Pastille décorative : elle accompagne toujours un titre,
                // qui porte le sens. Sans ça, VoiceOver lisait le nom du
                // symbole, « leaf » par exemple (A25).
                .accessibilityHidden(true)
        }
    }
}

extension SettingsIconBadge {
    init(icon: String, size: CGFloat = 42) {
        self.init(systemImage: "", tint: ArboreDesign.Colors.primaryGreen, size: size, icon: icon)
    }
}

struct SettingsInfoRow: View {
    let systemImage: String
    let title: String
    var subtitle: String?
    var tint: Color = ArboreDesign.Colors.primaryGreen

    var body: some View {
        HStack(alignment: .top, spacing: ArboreDesign.Spacing.sm) {
            SettingsIconBadge(systemImage: systemImage, tint: tint, size: 38)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(ArboreDesign.Typography.body)
                    .foregroundColor(ArboreDesign.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if let subtitle {
                    Text(subtitle)
                        .font(ArboreDesign.Typography.caption)
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)
        }
    }
}

struct SettingsToggleRow: View {
    let systemImage: String
    let title: String
    var subtitle: String?
    @Binding var isOn: Bool
    var tint: Color = ArboreDesign.Colors.primaryGreen

    var body: some View {
        HStack(alignment: .top, spacing: ArboreDesign.Spacing.sm) {
            SettingsIconBadge(systemImage: systemImage, tint: tint, size: 38)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(ArboreDesign.Typography.body)
                    .foregroundColor(ArboreDesign.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if let subtitle {
                    Text(subtitle)
                        .font(ArboreDesign.Typography.caption)
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: ArboreDesign.Spacing.sm)

            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(ArboreDesign.Colors.primaryGreen)
        }
    }
}

struct SettingsDivider: View {
    var body: some View {
        Divider()
            .background(ArboreDesign.Colors.border)
    }
}


// MARK: - Zones de toucher (UI Kit §9, accessibilité A28 et A32)

extension View {
    /// Zone de toucher d'au moins 44 × 44 pt, le repère d'Apple et du UI Kit
    /// (§9), sans changer le dessin : le cadre s'agrandit autour du contenu,
    /// et toute sa surface réagit. À poser dans le `label` d'un bouton, pas
    /// autour : c'est le label qui fixe la zone qui réagit.
    ///
    /// `cote` sert aux feuilles qu'iOS affiche réduites (hauteur moyenne :
    /// 386/402 de la largeur), où 46 pt donnent 44 à l'écran.
    func zoneDeToucherMinimale(_ cote: CGFloat = 44) -> some View {
        frame(minWidth: cote, minHeight: cote)
            .contentShape(Rectangle())
    }

    /// Rend à la mise en page la marge que `zoneDeToucherMinimale()` ajoute
    /// autour d'un dessin plus petit que la zone (accessibilité A37) : le
    /// bouton réagit sur 44 × 44 pt mais n'occupe que la place de son
    /// dessin, donc rien ne bouge autour de lui. À poser sur le bouton, dont
    /// le label porte `zoneDeToucherMinimale()`.
    func placeDuDessin(_ dessin: CGFloat, zone: CGFloat = 44) -> some View {
        padding(-max(0, zone - dessin) / 2)
    }
}

/// Œil d'un champ de mot de passe. Il grandit avec le texte (A28 : il restait
/// à 18 pt aux tailles Accessibilité), réagit sur 44 × 44 pt (A32) et dit ce
/// qu'il fait : VoiceOver lisait « Afficher », le nom du symbole.
struct PasswordVisibilityButton: View {
    @Binding var isVisible: Bool

    var body: some View {
        Button {
            withAnimation { isVisible.toggle() }
        } label: {
            Image(systemName: isVisible ? "eye.slash" : "eye")
                .font(ArboreFont.scaled(size: 17, weight: .semibold))
                .foregroundColor(ArboreDesign.Colors.textSecondary)
                .zoneDeToucherMinimale()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.t(isVisible ? "AUTH_HIDE_PASSWORD" : "AUTH_SHOW_PASSWORD"))
    }
}
