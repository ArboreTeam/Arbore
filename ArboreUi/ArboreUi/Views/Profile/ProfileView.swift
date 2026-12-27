import SwiftUI
import FirebaseAuth
import Firebase
import PhotosUI

// MARK: - Vue Principale
struct ProfileView: View {
    @AppStorage("isLoggedIn") var isLoggedIn = false
    @EnvironmentObject var themeManager: ThemeManager

    @StateObject var userService = UserService()
    @State private var userNameFetchError: String? = nil
    #if DEBUG && SHOW_DEBUG_TOOLS
    @AppStorage(ARSceneLighting.debugLegacyKey) private var arDebugLegacyLighting = false
    @AppStorage(ARSceneLighting.debugNoShadowKey) private var arDebugNoGroundShadow = false
    #endif

    #if DEBUG
    #endif

    // name
    @State private var firstName: String = ""
    @State private var lastName: String = ""

    // profile image
    @State private var profileImage: UIImage? = nil
    @State private var showImagePicker = false
    @State private var isUploading = false
    @State private var uploadError: String? = nil

    private var fullName: String {
        let prenom = firstName.isEmpty ? NSLocalizedString("PROFILE_USER_DEFAULT", comment: "") : firstName
        return lastName.isEmpty ? prenom : "\(prenom) \(lastName)"
    }

    private var initials: String {
        let f = firstName.first.map(String.init) ?? ""
        let l = lastName.first.map(String.init) ?? ""
        return (f + l).uppercased()
    }

    @State private var selectedDestination: DestinationItem? = nil
    /// F17 : un invité peut convertir sa session en compte sans perdre ses jardins.
    @State private var showGuestSignUp = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject private var guestState = GuestSessionState.shared
    /// Nom et initiales suivent le compte sans attendre un nouveau `onAppear`
    /// (F17 : après une liaison, l'uid ne change pas).
    @ObservedObject private var identity = AccountIdentityState.shared

    var body: some View {
        // Friction F5 : les réglages étaient ouverts en plein écran, sans pile
        // de navigation, donc sans retour par balayage. Ils sont maintenant
        // poussés ; la barre d'onglets reste masquée comme avant.
        NavigationStack {
            profileContent
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(item: $selectedDestination) { dest in
                    dest.view
                        .environmentObject(themeManager)
                        .environment(\.settingsPageIsPushed, true)
                        .toolbar(.hidden, for: .tabBar)
                }
        }
    }

    private var profileContent: some View {
        AppBackground {
            ScrollView {
                VStack(spacing: ArboreDesign.Spacing.xl) {
                    header()
                    currentPlanSection()
                    settingsSectionsGroup()
                    footerSection()
                }
                .padding(.horizontal, ArboreDesign.Spacing.screenHorizontal)
                .padding(.vertical, ArboreDesign.Spacing.lg)
            }
        }
        .onAppear {
            identity.refresh()
            loadUserData()
            fetchProfileImage()
            // Comptes inscrits par e-mail avant la 1.1.1 (3) : nom absent de
            // Firebase, présent au backend. La recopie rafraîchit `identity`.
            Task { await DisplayNameRepair.repairIfNeeded() }
        }
        .onChange(of: identity.snapshot) { _, _ in
            loadUserData()
            fetchProfileImage()
        }
        .sheet(isPresented: $showImagePicker) {
            PhotoPicker(selectedImage: $profileImage) { image in
                if let img = image {
                    Task { await uploadProfileImage(img) }
                }
            }
        }
    }

    /// Marge entre les initiales et le bord du rond de 90 pt (A37).
    static let margeDesInitiales: CGFloat = 12

    // MARK: - Header (single line name + editable photo)
    private func header() -> some View {
        AppCard {
            VStack(alignment: .center, spacing: ArboreDesign.Spacing.md) {
                ZStack(alignment: .bottomTrailing) {
                    Group {
                        if let img = profileImage {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                        } else {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        gradient: Gradient(colors: [
                                            ArboreDesign.Colors.secondaryGreen,
                                            ArboreDesign.Colors.primaryGreen
                                        ]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .overlay(
                                    Text(initials.isEmpty ? NSLocalizedString("PROFILE_USER_DEFAULT", comment: "Default user display name") : initials)
                                        .font(ArboreFont.scaled(size: 32, weight: .bold))
                                        .foregroundColor(.white)
                                        // Les initiales vivent dans un cercle de
                                        // 90 pt : plafonnées, elles y tiennent
                                        // entières (« C. » au texte le plus grand,
                                        // accessibilité A15). Le nom complet est
                                        // juste dessous, et lui grandit.
                                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                                        .minimumScaleFactor(0.6)
                                        .lineLimit(1)
                                        .accessibilityIdentifier("profile.avatar.initials")
                                        // Marge dans le rond (A37) : sans elle,
                                        // « CM » touchait le bord au texte le plus
                                        // grand ; le texte rapetisse plutôt.
                                        .padding(.horizontal, Self.margeDesInitiales)
                                )
                        }
                    }
                    .frame(width: 90, height: 90)
                    .clipShape(Circle())
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("profile.avatar")
                    .overlay(
                        Circle()
                            .stroke(ArboreDesign.Colors.card, lineWidth: 3)
                    )
                    .shadow(color: ArboreDesign.Colors.primaryGreen.opacity(0.18), radius: 12, x: 0, y: 6)

                    Button(action: { showImagePicker = true }) {
                        Image(systemName: "camera.fill")
                            .font(ArboreFont.icon("camera.fill", size: 15, weight: .bold, inside: 36))
                            .foregroundColor(ArboreDesign.Colors.primaryGreen)
                            .frame(width: 36, height: 36)
                            .background(ArboreDesign.Colors.softSurface)
                            .clipShape(Circle())
                            .overlay(
                                Circle()
                                    .stroke(ArboreDesign.Colors.card, lineWidth: 2)
                            )
                            .zoneDeToucherMinimale()
                    }
                    .buttonStyle(.plain)
                    .placeDuDessin(36)
                    .accessibilityLabel(NSLocalizedString("PROFILE_CHANGE_PHOTO", comment: ""))
                    .accessibilityIdentifier("profile.photo")
                    .offset(x: 6, y: 6)
                }

                VStack(alignment: .center, spacing: 4) {
                    // Un seul texte : prénom et nom passent à la ligne ensemble.
                    // En deux textes côte à côte, au texte le plus grand, chacun
                    // se coupait dans sa colonne et les deux s'entremêlaient
                    // (« Cami Marti / lle n », accessibilité A15).
                    Text(fullName)
                        .font(ArboreDesign.Typography.pageTitle)
                        .foregroundColor(ArboreDesign.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)

                    if isUploading {
                        Text(L10n.t("PROFILE_UPLOADING"))
                            .font(ArboreDesign.Typography.caption)
                            .foregroundColor(ArboreDesign.Colors.textSecondary)
                    } else if let err = uploadError {
                        Text(err)
                            .font(ArboreDesign.Typography.caption)
                            .foregroundColor(ArboreDesign.Colors.danger)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Current Plan Section
    private func currentPlanSection() -> some View {
        SubscriptionPlanCard()
    }

    // MARK: - Settings groups
    private func settingsSectionsGroup() -> some View {
        VStack(spacing: ArboreDesign.Spacing.xl) {
            settingsSection(
                title: NSLocalizedString("PROFILE_ACCOUNT_TITLE", comment: ""),
                items: [
                    SettingRowItem(icon: ArboreIcons.carteProfil, label: NSLocalizedString("PROFILE_PERSONAL_DETAILS", comment: ""), destination: PersonalDetailsView().environmentObject(themeManager)),
                    SettingRowItem(icon: ArboreIcons.cle, label: NSLocalizedString("PROFILE_CHANGE_PASSWORD", comment: ""), destination: ChangePasswordView().environmentObject(themeManager)),
                    SettingRowItem(icon: ArboreIcons.cadenas, label: NSLocalizedString("PROFILE_PRIVACY_POLICY", comment: ""), destination: PrivacyPolicyView().environmentObject(themeManager)),
                    SettingRowItem(icon: ArboreIcons.infoFeuille, label: NSLocalizedString("PROFILE_TERMS", comment: ""), destination: TermsConditionsView().environmentObject(themeManager)),
                    SettingRowItem(icon: ArboreIcons.motteLevee, label: NSLocalizedString("PROFILE_DOWNLOAD_DATA", comment: "Download My Data"), destination: DataExportView().environmentObject(themeManager)),
                    SettingRowItem(icon: ArboreIcons.alerteOctogone, label: NSLocalizedString("PROFILE_CLOSE_ACCOUNT", comment: ""), destination: CloseAccountView().environmentObject(themeManager))
                ]
            )

            settingsSection(
                title: NSLocalizedString("PROFILE_PRIVACY_SECTION", comment: ""),
                items: [
                    SettingRowItem(icon: ArboreIcons.bouclierCheck, label: NSLocalizedString("PROFILE_PRIVACY_SETTINGS", comment: ""), destination: PrivacySettingsView().environmentObject(themeManager))
                ]
            )

            settingsSection(
                title: NSLocalizedString("PROFILE_SETTINGS_SECTION", comment: ""),
                items: [
                    SettingRowItem(icon: ArboreIcons.cloche, label: NSLocalizedString("PROFILE_NOTIFICATIONS", comment: ""), destination: NotificationsView().environmentObject(themeManager)),
                    SettingRowItem(icon: ArboreIcons.palette, label: NSLocalizedString("PROFILE_APPEARANCE", comment: ""), destination: AppearanceView().environmentObject(themeManager))
                ]
            )

            settingsSection(
                title: NSLocalizedString("PROFILE_APP_INFO", comment: ""),
                items: [
                    SettingRowItem(icon: ArboreIcons.accessibilite, label: NSLocalizedString("PROFILE_ACCESSIBILITY", comment: ""), destination: AccessibilityView().environmentObject(themeManager)),
                    SettingRowItem(icon: ArboreIcons.infoFeuille, label: NSLocalizedString("PROFILE_ABOUT", comment: ""), destination: AboutUsView().environmentObject(themeManager))
                ]
            )

            #if DEBUG && SHOW_DEBUG_TOOLS
            VStack(alignment: .leading, spacing: ArboreDesign.Spacing.sm) {
                SectionTitle(title: "Debug Tools")

                // Sentry (#205) : envoie un event de test pour vérifier le DSN.
                // No-op si Sentry n'est pas configuré dans Secrets.xcconfig.
                Button(action: { SentryManager.sendTestEvent() }) {
                    SettingsRow(
                        systemImage: "ladybug",
                        title: "Send Sentry test event",
                        tint: ArboreDesign.Colors.accentGold
                    )
                }
                .buttonStyle(.plain)

                // Éclairage de la RA : revient à l'ancienne lumière collée à la
                // caméra, pour comparer. Rien ne s'affiche dans la vue RA elle-même.
                Toggle(isOn: $arDebugLegacyLighting) {
                    Label("Ancien éclairage RA (lumière caméra)", systemImage: "flashlight.on.fill")
                        .font(ArboreDesign.Typography.body)
                        .foregroundColor(ArboreDesign.Colors.textPrimary)
                }
                .tint(ArboreDesign.Colors.primaryGreen)
                .padding(.horizontal, ArboreDesign.Spacing.md)

                // Ombre au sol de la RA : la coupe, pour comparer les images
                // par seconde et l'état thermique avec et sans elle.
                Toggle(isOn: $arDebugNoGroundShadow) {
                    Label("Sans ombre au sol en RA", systemImage: "shadow")
                        .font(ArboreDesign.Typography.body)
                        .foregroundColor(ArboreDesign.Colors.textPrimary)
                }
                .tint(ArboreDesign.Colors.primaryGreen)
                .padding(.horizontal, ArboreDesign.Spacing.md)
            }
            #endif
        }
    }

    private func settingsSection(title: String, items: [SettingRowItem]) -> some View {
        VStack(alignment: .leading, spacing: ArboreDesign.Spacing.sm) {
            SectionTitle(title: title)

            VStack(spacing: ArboreDesign.Spacing.xs) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    Button(action: { selectedDestination = DestinationItem(view: item.destination) }) {
                        SettingsRow(icon: item.icon, title: item.label)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Footer
    private func footerSection() -> some View {
        VStack(spacing: ArboreDesign.Spacing.md) {
            Text(String(format: NSLocalizedString("PROFILE_VERSION", comment: ""), appVersion))
                .font(ArboreDesign.Typography.caption)
                .foregroundColor(ArboreDesign.Colors.textSecondary)

            if guestState.isGuest {
                VStack(spacing: ArboreDesign.Spacing.xs) {
                    Text(L10n.t("GUEST_LINK_PROFILE_HINT"))
                        .font(ArboreDesign.Typography.caption)
                        .foregroundColor(ArboreDesign.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                    Button { showGuestSignUp = true } label: {
                        Text(L10n.t("GUEST_ACCOUNT_REQUIRED_CTA"))
                    }
                    .buttonStyle(.arborePrimary)
                    .accessibilityIdentifier("profile.createAccount")
                }
            }

            Button(action: logout) {
                HStack(spacing: ArboreDesign.Spacing.xs) {
                    // Aux tailles Accessibilité, l'icône prenait la largeur du
                    // mot, coupé en « déconnecte / r ». Le texte suffit.
                    if !dynamicTypeSize.isAccessibilitySize {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .accessibilityHidden(true)
                    }
                    Text(NSLocalizedString("PROFILE_LOGOUT", comment: ""))
                }
            }
            .buttonStyle(.arboreDanger)
        }
        .padding(.top, ArboreDesign.Spacing.sm)
        .padding(.bottom, ArboreDesign.Spacing.xxl)
        // Hors du `if` : la liaison rend `isGuest` faux pendant que l'inscription
        // est encore ouverte (vérification de l'e-mail). Attachée au bouton, la
        // feuille se fermerait au milieu du parcours.
        .guestSignUpSheet(isPresented: $showGuestSignUp)
        .onAppear { guestState.refresh() }
    }

    // MARK: - Networking / helpers
    private func uploadProfileImage(_ image: UIImage) async {
        await MainActor.run {
            isUploading = true
            uploadError = nil
        }

        do {
            try saveProfileImageLocally(image)
            await MainActor.run {
                self.profileImage = image
                self.isUploading = false
            }
        } catch {
            await MainActor.run {
                self.uploadError = "Impossible de sauvegarder la photo."
                self.isUploading = false
            }
        }
    }

    private func fetchProfileImage() {
        guard let image = loadLocalProfileImage() else { return }
        profileImage = image
    }

    private var profileImageURL: URL? {
        guard let uid = Auth.auth().currentUser?.uid else { return nil }
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ProfileImages", isDirectory: true)
        return directory.appendingPathComponent("\(uid).jpg")
    }

    private func saveProfileImageLocally(_ image: UIImage) throws {
        guard let url = profileImageURL else { return }
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        guard let data = image.normalizedProfileImage().jpegData(compressionQuality: 0.86) else {
            throw CocoaError(.fileWriteUnknown)
        }

        try data.write(to: url, options: [.atomic])
    }

    private func loadLocalProfileImage() -> UIImage? {
        guard let url = profileImageURL,
              FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url) else {
            return nil
        }

        return UIImage(data: data)
    }

    private func loadUserData() {
        #if DEBUG
        if MockGarden.estActif { firstName = MockGarden.prenom; lastName = MockGarden.nom; return }
        #endif
        guard Auth.auth().currentUser != nil else { return }
        let parts = identity.snapshot.nameParts
        self.firstName = parts.first.isEmpty
            ? NSLocalizedString("PROFILE_USER_DEFAULT", comment: "")
            : parts.first
        self.lastName = parts.last
    }

    private func loadFallbackFromAuth() {
        if let user = Auth.auth().currentUser {
            self.firstName = user.displayName ?? NSLocalizedString("PROFILE_USER_DEFAULT", comment: "")
        }
    }

    private func logout() {
        do {
            // #394 — les consentements sont les SEULES données locales liées au
            // compte qu'on peut effacer sans perte : le serveur en détient la
            // preuve et PrivacySettingsView la relit à la connexion suivante.
            // Sans cela, le compte suivant hérite des choix du précédent — dont
            // privacy_shareData, qui gouverne l'activation de Sentry.
            //
            // Rien d'autre n'est supprimé : scènes AR, chat et routines
            // n'existent que sur l'appareil et sont masqués, pas effacés.
            LocalDataOwnership.clearConsentStateOnLogout()
            try Auth.auth().signOut()
            isLoggedIn = false
        } catch {
            print("Erreur de déconnexion Firebase :", error.localizedDescription)
        }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }
}

private extension UIImage {
    func normalizedProfileImage(maxDimension: CGFloat = 600) -> UIImage {
        let longestSide = max(size.width, size.height)
        guard longestSide > maxDimension else { return self }

        let scale = maxDimension / longestSide
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: targetSize))
        }
    }
}

// Preview
#Preview {
    ProfileView()
        .environmentObject(ThemeManager())
}
