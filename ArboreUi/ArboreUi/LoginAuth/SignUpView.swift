import FirebaseAuth
import SwiftUI
import Firebase

struct SignUpView: View {
    @Environment(\.dismiss) var dismiss
    @AppStorage("isLoggedIn") var isLoggedIn = false

    @State private var name = ""
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var email = ""
    @State private var password = ""
    @State private var isPasswordVisible = false
    @State private var signUpError: String? = nil
    @State private var emailVerificationSent = false
    @State private var verificationMessage = ""
    @State private var showVerificationScreen = false
    @State private var registeredEmail: String = ""
    @StateObject private var authViewModel = AuthenticationView()
    @StateObject private var appleAuth = AppleAuthService()
    @FocusState private var focusedField: Field?

    /// F17 : l'écran a été ouvert depuis une session invité. Le compte créé est
    /// alors RATTACHÉ à cette session (même uid) au lieu d'en créer une autre.
    @State private var startedAsGuest = GuestSession.isGuest
    /// Compte déjà existant : avertissement avant d'abandonner les jardins.
    @State private var linkConflict: GuestLinkConflict?
    /// Lien e-mail acquis, e-mail pas encore vérifié : aucun appel backend, le
    /// profil est créé à la vérification (`PendingLinkedProfileStore`).
    @State private var linkedPendingVerification = false

    /// Acceptation ACTIVE des CGU et de la politique (#841). L'inscription ne
    /// valait acceptation que par l'usage : rien ne prouvait la lecture, et la
    /// version acceptée n'était pas enregistrée.
    @State private var hasAcceptedDocuments = false

    enum Field {
        case name, email, password
    }

    var isFormValid: Bool {
        !firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !lastName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        hasAcceptedDocuments
    }

    var body: some View {
        ZStack {
            LinearGradient(
                gradient: Gradient(colors: [ArboreDesign.Colors.background, ArboreDesign.Colors.background]),
                startPoint: .top,
                endPoint: .bottom
            ).ignoresSafeArea()
            .onTapGesture {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            }

            ScrollView {
                VStack(spacing: 25) {
                    VStack(spacing: 8) {
                        Text("Arbore")
                            .accessibilityAddTraits(.isHeader)
                            .font(ArboreFont.scaled(size: 42, weight: .bold, design: .rounded))
                            .foregroundColor(ArboreDesign.Colors.textPrimary)

                        Text(L10n.t("AUTH_TAGLINE"))
                            .font(ArboreFont.scaled(size: 18, weight: .medium, design: .rounded))
                            .foregroundColor(ArboreDesign.Colors.textSecondary)

                        if startedAsGuest {
                            Text(L10n.t("GUEST_LINK_SIGNUP_HINT"))
                                .font(ArboreFont.scaled(size: 14))
                                .foregroundColor(ArboreDesign.Colors.textSecondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 30)
                                .accessibilityIdentifier("signup.guestHint")
                        }
                    }

                    VStack(spacing: 14) {
                        TextField("", text: $firstName)
                            .accessibilityLabel(L10n.t("AUTH_FIRST_NAME"))
                            .focused($focusedField, equals: .name)
                            .placeholder(when: firstName.isEmpty) {
                                Text(L10n.t("AUTH_FIRST_NAME")).foregroundColor(ArboreDesign.Colors.placeholder)
                            }
                            .foregroundColor(ArboreDesign.Colors.textPrimary)
                            .padding()
                            .background(ArboreDesign.Colors.card)
                            .cornerRadius(ArboreDesign.Radius.medium)
                            .tint(ArboreDesign.Colors.primaryGreen)
                            .overlay(
                                RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium)
                                    .stroke(focusedField == .name ? ArboreDesign.Colors.primaryGreen : ArboreDesign.Colors.fieldBorder, lineWidth: 1)
                            )
                            .submitLabel(.next)
                            .onSubmit { focusedField = .email }

                        TextField("", text: $lastName)
                            .accessibilityLabel(L10n.t("AUTH_LAST_NAME"))
                            .focused($focusedField, equals: .name)
                            .placeholder(when: lastName.isEmpty) {
                                Text(L10n.t("AUTH_LAST_NAME")).foregroundColor(ArboreDesign.Colors.placeholder)
                            }
                            .foregroundColor(ArboreDesign.Colors.textPrimary)
                            .padding()
                            .background(ArboreDesign.Colors.card)
                            .cornerRadius(ArboreDesign.Radius.medium)
                            .tint(ArboreDesign.Colors.primaryGreen)
                            .overlay(
                                RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium)
                                    .stroke(focusedField == .name ? ArboreDesign.Colors.primaryGreen : ArboreDesign.Colors.fieldBorder, lineWidth: 1)
                            )
                            .submitLabel(.next)
                            .onSubmit { focusedField = .email }

                        TextField("", text: $email)
                            .accessibilityLabel(L10n.t("AUTH_EMAIL"))
                            .focused($focusedField, equals: .email)
                            .placeholder(when: email.isEmpty) {
                                Text(L10n.t("AUTH_EMAIL")).foregroundColor(ArboreDesign.Colors.placeholder)
                            }
                            .foregroundColor(ArboreDesign.Colors.textPrimary)
                            .padding()
                            .background(ArboreDesign.Colors.card)
                            .cornerRadius(ArboreDesign.Radius.medium)
                            .tint(ArboreDesign.Colors.primaryGreen)
                            .overlay(
                                RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium)
                                    .stroke(focusedField == .email ? ArboreDesign.Colors.primaryGreen : ArboreDesign.Colors.fieldBorder, lineWidth: 1)
                            )
                            .submitLabel(.next)
                            .onSubmit { focusedField = .password }

                        ZStack(alignment: .trailing) {
                            Group {
                                if isPasswordVisible {
                                    TextField("", text: $password)
                                        .accessibilityLabel(L10n.t("AUTH_PASSWORD"))
                                        .focused($focusedField, equals: .password)
                                        .placeholder(when: password.isEmpty) {
                                            Text(L10n.t("AUTH_PASSWORD")).foregroundColor(ArboreDesign.Colors.placeholder)
                                        }
                                        .submitLabel(.go)
                                } else {
                                    SecureField("", text: $password)
                                        .accessibilityLabel(L10n.t("AUTH_PASSWORD"))
                                        .focused($focusedField, equals: .password)
                                        .placeholder(when: password.isEmpty) {
                                            Text(L10n.t("AUTH_PASSWORD")).foregroundColor(ArboreDesign.Colors.placeholder)
                                        }
                                        .submitLabel(.go)
                                }
                            }
                            .foregroundColor(ArboreDesign.Colors.textPrimary)
                            .padding()
                            .background(ArboreDesign.Colors.card)
                            .cornerRadius(ArboreDesign.Radius.medium)
                            .tint(ArboreDesign.Colors.primaryGreen)
                            .overlay(
                                RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium)
                                    .stroke(focusedField == .password ? ArboreDesign.Colors.primaryGreen : ArboreDesign.Colors.fieldBorder, lineWidth: 1)
                            )

                            Button(action: {
                                isPasswordVisible.toggle()
                            }) {
                                Image(systemName: isPasswordVisible ? "eye.slash" : "eye")
                                    .resizable()
                                    .frame(width: 18, height: 18)
                                    .foregroundColor(ArboreDesign.Colors.textSecondary)
                                    .padding(.trailing, 12)
                            }
                        }
                    }
                    .padding(.horizontal, 30)

                    // Acceptation active des documents (#841). La case gouverne les
                    // TROIS chemins de création de compte — e-mail, Apple, Google —
                    // sans quoi elle ne fermerait qu'une porte sur trois.
                    VStack(spacing: 6) {
                        Button(action: { hasAcceptedDocuments.toggle() }) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Image(systemName: hasAcceptedDocuments ? "checkmark.square.fill" : "square")
                                    .foregroundColor(hasAcceptedDocuments ? ArboreDesign.Colors.primaryGreen : ArboreDesign.Colors.textSecondary)
                                Text(L10n.t("AUTH_AGREE_CHECKBOX"))
                                    .foregroundColor(ArboreDesign.Colors.textSecondary)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                        // La case dit ce qu'elle fait accepter : « J'ai lu et j'accepte
                        // les » seul laissait la phrase en suspens (A27).
                        .accessibilityLabel(L10n.libelleAcceptationDocuments)
                        .accessibilityAddTraits(hasAcceptedDocuments ? [.isButton, .isSelected] : .isButton)

                        VStack(spacing: 2) {
                            NavigationLink(destination: TermsConditionsView()) {
                                Text(NSLocalizedString("AUTH_AGREE_TERMS", comment: ""))
                                    .foregroundColor(ArboreDesign.Colors.primaryGreen)
                                    .underline()
                            }

                            HStack(spacing: 4) {
                                Text(NSLocalizedString("AUTH_AGREE_AND", comment: ""))
                                    .foregroundColor(ArboreDesign.Colors.textSecondary)

                                NavigationLink(destination: PrivacyPolicyView()) {
                                    Text(NSLocalizedString("AUTH_AGREE_PRIVACY", comment: ""))
                                        .foregroundColor(ArboreDesign.Colors.primaryGreen)
                                        .underline()
                                }
                            }
                        }
                    }
                    .font(.footnote)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 30)

                    Button(action: registerUser) {
                        Text(L10n.t("AUTH_SIGN_UP"))
                            .fontWeight(.semibold)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(isFormValid ? ArboreDesign.Colors.primaryButton : ArboreDesign.Colors.primaryButton.opacity(0.4))
                            .cornerRadius(ArboreDesign.Radius.button)
                    }
                    .disabled(!isFormValid)
                    .padding(.horizontal, 30)
                    .scaleEffect(isFormValid ? 1.0 : 0.98)
                    .animation(.easeInOut(duration: 0.2), value: isFormValid)
                    
                    if !verificationMessage.isEmpty {
                        Text(verificationMessage)
                            .foregroundColor(ArboreDesign.Colors.success)
                            .font(.footnote)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 30)
                    }
                    
                    if let errorMessage = signUpError {
                        Text(errorMessage)
                            .foregroundColor(ArboreDesign.Colors.danger)
                            .font(.footnote)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 30)
                            .transition(.opacity)
                    }

                    HStack {
                        Rectangle().fill(ArboreDesign.Colors.border).frame(height: 1)
                        Text(L10n.t("AUTH_OR"))
                            .foregroundColor(ArboreDesign.Colors.textSecondary)
                            .padding(.horizontal)
                        Rectangle().fill(ArboreDesign.Colors.border).frame(height: 1)
                    }
                    .padding(.horizontal, 30)

                    VStack(spacing: 12) {
                        // Bouton SIWA natif (conforme HIG) — cf. AppleSignInButton.
                        AppleSignInButton(appleAuth: appleAuth)
                            .padding(.horizontal, 30)
                            .disabled(!hasAcceptedDocuments)
                            .opacity(hasAcceptedDocuments ? 1.0 : 0.4)

                        Button(action: {
                            authViewModel.signInWithGoogle()
                        }) {
                            HStack {
                                Image("google")
                                    .resizable()
                                    .frame(width: 18, height: 18)
                                Text(L10n.t("AUTH_CONTINUE_GOOGLE"))
                                    .fontWeight(.medium)
                            }
                            .padding()
                            .frame(maxWidth: .infinity)
                            .foregroundColor(ArboreDesign.Colors.textPrimary)
                            .background(ArboreDesign.Colors.card)
                            .overlay(RoundedRectangle(cornerRadius: ArboreDesign.Radius.button).stroke(ArboreDesign.Colors.border))
                            .cornerRadius(ArboreDesign.Radius.button)
                        }
                        .disabled(!hasAcceptedDocuments)
                        .opacity(hasAcceptedDocuments ? 1.0 : 0.4)
                        .padding(.horizontal, 30)
                    }

                    // Depuis une session invité, ni « se connecter » ni « continuer
                    // sans compte » : l'invité l'est déjà, et se connecter à un
                    // compte existant passe par les trois fournisseurs ci-dessus,
                    // avec l'avertissement sur ses jardins.
                    if !startedAsGuest {
                        HStack {
                            Text(L10n.t("AUTH_HAVE_ACCOUNT"))
                                .foregroundColor(ArboreDesign.Colors.textSecondary)

                            Button(action: {
                                dismiss()
                            }) {
                                Text(L10n.t("AUTH_LOGIN"))
                                    .fontWeight(.semibold)
                                    .foregroundColor(ArboreDesign.Colors.primaryGreen)
                            }
                        }
                        .font(.footnote)
                        .padding(.top, 8)

                        // Accès invité (#391), en bas de l'inscription comme sur
                        // l'écran de connexion.
                        ContinueAsGuestButton {
                            isLoggedIn = true
                            dismiss()
                        }
                        .padding(.top, 4)
                    }

                    Spacer(minLength: 20)
                }
                .padding(.top, 40)
                .navigationDestination(isPresented: $showVerificationScreen) {
                    VerifyEmailView(
                        email: registeredEmail,
                        onResend: {
                            Auth.auth().currentUser?.sendEmailVerification(completion: { error in
                                if let error = error {
                                    self.signUpError = "Resend failed: \(error.localizedDescription)"
                                } else {
                                    self.signUpError = nil
                                }
                            })
                        },
                        onBackToLogin: {
                            dismiss()
                        },
                        provisionAfterVerification: linkedPendingVerification ? {
                            let ok = await PendingLinkedProfileStore.completeIfPending()
                            if ok { linkedPendingVerification = false }
                            return ok
                        } : nil
                    )
                }
            }
        }
        .toolbar {
            if startedAsGuest {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.t("COMMON_CANCEL")) {
                        if linkedPendingVerification {
                            // Compte lié mais non vérifié : le backend le
                            // refuserait. Session fermée, uid et jardins gardés,
                            // reconnexion possible une fois l'e-mail vérifié.
                            GuestSession.exitToAuthentication()
                        } else {
                            dismiss()
                        }
                    }
                        .accessibilityIdentifier("signup.cancel")
                }
            }
        }
        .interactiveDismissDisabled(linkedPendingVerification)
        .guestLinkConflictAlert($linkConflict)
        .guestLinkConflictAlert(Binding(
            get: { appleAuth.linkConflict ?? authViewModel.linkConflict },
            set: { newValue in
                if newValue == nil {
                    appleAuth.linkConflict = nil
                    authViewModel.linkConflict = nil
                }
            }
        ))
        // Session invité : l'interface principale reste montée derrière, donc
        // rien ne ferme l'écran à la place du basculement de `isLoggedIn`.
        .onChange(of: appleAuth.isLoginSuccessed) { _, ok in
            if ok && startedAsGuest { dismiss() }
        }
        .onChange(of: authViewModel.isLoginSuccessed) { _, ok in
            if ok && startedAsGuest { dismiss() }
        }
    }

    func registerUser() {
        signUpError = nil // on reset l’erreur précédente

        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        self.registeredEmail = trimmedEmail
        let trimmedPassword = password.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedFirst = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLast = lastName.trimmingCharacters(in: .whitespacesAndNewlines)
        let fullName = AccountIdentity.signUpFullName(first: trimmedFirst, last: trimmedLast)

        // F17 : depuis une session invité, on rattache l'e-mail à cette session
        // (même uid, donc mêmes jardins) au lieu de créer un autre utilisateur.
        //
        // La porte est fermée AVANT le lien : un e-mail lié n'est pas vérifié,
        // et tout appel authentifié ferait répondre `EMAIL_NOT_VERIFIED`, donc
        // déconnecter.
        Task {
            let wasGuest = GuestSession.isGuest
            if wasGuest, let uid = Auth.auth().currentUser?.uid { EmailVerificationGate.begin(uid: uid) }
            let credential = EmailAuthProvider.credential(withEmail: trimmedEmail, password: trimmedPassword)
            switch await GuestLinking.attempt(credential: credential) {
            case .notGuest:
                createUserAndProvision(email: trimmedEmail, password: trimmedPassword, fullName: fullName)
            case .linked(let uid, _):
                guard let user = Auth.auth().currentUser else { return }
                // Ni profil ni consentements maintenant : ils attendent la
                // vérification de l'e-mail.
                PendingLinkedProfileStore.save(PendingLinkedProfile(uid: uid, name: fullName))
                EmailVerificationGate.begin(uid: uid)
                // Le Profil ne lit que le `displayName` Firebase : sans ça, il
                // afficherait « User ». Appel Firebase, pas backend : la porte
                // de vérification ne le bloque pas.
                await AccountIdentity.commitDisplayNameIfMissing(fullName, for: user)
                await MainActor.run { self.linkedPendingVerification = true }
                user.sendEmailVerification { error in
                    DispatchQueue.main.async {
                        if let error = error {
                            self.signUpError = self.verificationEmailErrorMessage(for: error)
                        } else {
                            self.emailVerificationSent = true
                        }
                        self.showVerificationScreen = true
                    }
                }
            case .alreadyInUse:
                EmailVerificationGate.clear()
                // Aucune fusion. L'invité est prévenu, puis retombe sur le
                // parcours d'avant : session fermée, connexion au compte existant.
                await MainActor.run {
                    linkConflict = GuestLinkConflict {
                        GuestSession.exitToAuthentication()
                    }
                }
            case .failed(let error):
                EmailVerificationGate.clear()
                await MainActor.run { self.signUpError = error.localizedDescription }
            }
        }
    }

    /// Parcours d'origine : création d'un nouvel utilisateur Firebase.
    private func createUserAndProvision(email trimmedEmail: String, password trimmedPassword: String, fullName: String) {
        Auth.auth().createUser(withEmail: trimmedEmail, password: trimmedPassword) { result, error in
            if let error = error {
                if AuthErrorCode(rawValue: (error as NSError).code) == .emailAlreadyInUse {
                    self.resendVerificationForExistingAccount(email: trimmedEmail, password: trimmedPassword)
                } else {
                    DispatchQueue.main.async {
                        self.signUpError = error.localizedDescription
                    }
                }
                return
            }

            guard let user = result?.user else {
                DispatchQueue.main.async {
                    self.signUpError = L10n.t("AUTH_UNEXPECTED_ERROR")
                }
                return
            }

            Task { await self.provisionBackend(for: user, fullName: fullName) }
        }
    }

    /// Profil backend, consentements, e-mail de vérification.
    ///
    /// Réservé à un utilisateur NEUF : le rollback le supprime. Un invité
    /// converti n'y passe jamais (profil différé, voir `registerUser`).
    private func provisionBackend(for user: FirebaseAuth.User, fullName: String) async {
        // 1) POST /users (Mongo) AVANT l'email de vérif — si ça échoue on
        // supprime le compte Firebase pour que l'utilisateur puisse
        // recommencer proprement (sinon: orphan Firebase user, cf #137).
        do {
            try await saveUserToBackendThrowing(
                uid: user.uid,
                email: user.email ?? "",
                name: fullName,
                createdAt: Date()
            )

            // 2) Nom dans le `displayName` Firebase, que lit le Profil
            // (sans lui, il affichait « User »).
            await AccountIdentity.commitDisplayNameIfMissing(fullName, for: user)

            // 3) Consentements RGPD (best-effort, on n'annule pas si ça loupe)
            recordInitialConsents(uid: user.uid)

            // 4) Envoyer l'email de vérification (best-effort aussi —
            // l'utilisateur peut le renvoyer depuis l'écran de vérif)
            user.sendEmailVerification { error in
                DispatchQueue.main.async {
                    if let error = error {
                        self.signUpError = self.verificationEmailErrorMessage(for: error)
                    } else {
                        self.emailVerificationSent = true
                    }
                    self.showVerificationScreen = true
                    self.isLoggedIn = false
                }
            }
        } catch {
            print("❌ POST /users a échoué après createUser — rollback Firebase user (uid=\(user.uid)):", error.localizedDescription)
            // Rollback : on supprime le user Firebase pour qu'il puisse
            // retenter sans tomber dans "email already in use".
            do {
                try await user.delete()
                print("🧹 Firebase user supprimé (rollback)")
            } catch {
                print("⚠️ Rollback Firebase échoué (l'utilisateur devra réessayer plus tard):", error.localizedDescription)
            }
            await MainActor.run {
                self.signUpError = self.signupBackendErrorMessage(for: error)
                self.isLoggedIn = false
            }
        }
    }

    private func signupBackendErrorMessage(for error: Error) -> String {
        if let networkError = error as? NetworkError {
            switch networkError {
            case .unauthorized:
                return NSLocalizedString("SIGNUP_BACKEND_UNAUTHORIZED", comment: "")
            case .noUser, .noToken:
                return NSLocalizedString("SIGNUP_BACKEND_AUTH_ISSUE", comment: "")
            default:
                return NSLocalizedString("SIGNUP_BACKEND_UNAVAILABLE", comment: "")
            }
        }
        return NSLocalizedString("SIGNUP_BACKEND_UNAVAILABLE", comment: "")
    }

    private func resendVerificationForExistingAccount(email: String, password: String) {
        Auth.auth().signIn(withEmail: email, password: password) { result, error in
            if error != nil {
                DispatchQueue.main.async {
                    self.signUpError = L10n.t("AUTH_EMAIL_ALREADY_ACCOUNT")
                }
                return
            }

            guard let user = result?.user else {
                DispatchQueue.main.async {
                    self.signUpError = L10n.t("AUTH_UNABLE_ACCESS_ACCOUNT")
                }
                return
            }

            if user.isEmailVerified {
                try? Auth.auth().signOut()
                DispatchQueue.main.async {
                    self.signUpError = L10n.t("AUTH_EMAIL_ALREADY_VERIFIED")
                }
                return
            }

            user.sendEmailVerification { error in
                DispatchQueue.main.async {
                    if let error = error {
                        self.signUpError = self.verificationEmailErrorMessage(for: error)
                    } else {
                        self.registeredEmail = email
                        self.emailVerificationSent = true
                        self.signUpError = nil
                        self.showVerificationScreen = true
                    }
                }
            }
        }
    }

    private func verificationEmailErrorMessage(for error: Error) -> String {
        if AuthErrorCode(rawValue: (error as NSError).code) == .tooManyRequests {
            return L10n.t("AUTH_VERIFY_TOO_MANY")
        }

        return L10n.f("AUTH_VERIFY_SEND_FAILED_FORMAT", error.localizedDescription)
    }
}
