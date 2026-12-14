import SwiftUI
import PhotosUI

// MARK: - Current plan card
struct SubscriptionPlanCard: View {
    /// Aux tailles d'accessibilité, la carte passe en colonne.
    ///
    /// En ligne, l'icône et la pastille « Gratuit / Actif » prennent une
    /// largeur fixe et laissent à la description une colonne si étroite que les
    /// mots se coupent en deux (« fonctionn / alités »). Empiler rend la
    /// largeur entière au texte. Pas de `minimumScaleFactor` : réduire la
    /// police irait contre le réglage que la personne vient de choisir.
    @Environment(\.dynamicTypeSize) private var tailleTexte

    var body: some View {
        AppCard {
            VStack(alignment: .leading, spacing: ArboreDesign.Spacing.md) {
                RoundedRectangle(cornerRadius: ArboreDesign.Radius.small, style: .continuous)
                    .fill(ArboreDesign.Colors.primaryGreen)
                    .frame(width: 52, height: 4)

                let enColonne = tailleTexte.isAccessibilitySize
                AnyLayout(enColonne
                          ? AnyLayout(VStackLayout(alignment: .leading, spacing: ArboreDesign.Spacing.md))
                          : AnyLayout(HStackLayout(alignment: .top, spacing: ArboreDesign.Spacing.md))) {
                    // Slot `profil.arbore-gratuit` du CSV : godet de semis.
                    // L'icône porte ses couleurs, donc plus de pastille teintée.
                    ArboreIcon(ArboreIcons.semisGodetOrganique, size: 46)

                    VStack(alignment: .leading, spacing: ArboreDesign.Spacing.xs) {
                        Text(L10n.t("PLAN_TITLE_STANDARD"))
                            .font(ArboreDesign.Typography.cardTitle)
                            .foregroundColor(ArboreDesign.Colors.textPrimary)

                        Text(L10n.t("SUBSCRIPTION_DESCRIPTION_STANDARD"))
                            .font(ArboreDesign.Typography.bodySmall)
                            .foregroundColor(ArboreDesign.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !enColonne { Spacer(minLength: ArboreDesign.Spacing.sm) }

                    VStack(alignment: enColonne ? .leading : .trailing,
                           spacing: ArboreDesign.Spacing.xs) {
                        Text(L10n.t("PLAN_FREE"))
                            .font(ArboreFont.scaled(size: 14, weight: .semibold))
                            .foregroundColor(ArboreDesign.Colors.primaryGreen)

                        Text(L10n.t("SUBSCRIPTION_BADGE_ACTIVE"))
                            .font(ArboreFont.scaled(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, ArboreDesign.Spacing.xs)
                            .padding(.vertical, 5)
                            .background(ArboreDesign.Colors.primaryGreen)
                            .clipShape(Capsule())
                    }
                }
            }
        }
    }
}

// MARK: - Setting Row Item
struct SettingRowItem {
    /// Nom d'icône de la direction artistique v2 (`ArboreIcons`).
    let icon: String
    let label: String
    let destination: AnyView

    init<V: View>(icon: String, label: String, destination: V) {
        self.icon = icon
        self.label = label
        self.destination = AnyView(destination)
    }
}

// MARK: - Destination Item
struct DestinationItem: Identifiable, Hashable {
    let id = UUID()
    let view: AnyView

    static func == (lhs: DestinationItem, rhs: DestinationItem) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

// MARK: - Photo Picker (PHPicker)
struct PhotoPicker: UIViewControllerRepresentable {
    @Binding var selectedImage: UIImage?
    var onComplete: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PhotoPicker
        init(_ parent: PhotoPicker) { self.parent = parent }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let item = results.first?.itemProvider,
                  item.canLoadObject(ofClass: UIImage.self) else {
                parent.onComplete(nil)
                return
            }
            item.loadObject(ofClass: UIImage.self) { image, error in
                DispatchQueue.main.async {
                    let uiimage = image as? UIImage
                    self.parent.selectedImage = uiimage
                    self.parent.onComplete(uiimage)
                }
            }
        }
    }
}

// Preview pour les composants
#Preview {
    SubscriptionPlanCard()
        .padding()
}
