import SwiftUI
import SwiftData
import PhotosUI
import Combine

struct ChatBotView: View {
    let showsDismissButton: Bool
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \ChatConversation.updatedAt, order: .reverse) private var conversations: [ChatConversation]
    @State private var activeConversationId: UUID? = nil
    @State private var inputText = ""
    @State private var isTyping = false
    @State private var conversationToRename: ChatConversation? = nil
    @State private var renameText = ""
    @State private var apiErrorMessage: String? = nil
    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var pendingImageData: Data? = nil
    /// Message retenu le temps de la divulgation préalable (#607). Il n'est pas
    /// inséré dans la conversation avant d'avoir une réponse : un tour de
    /// l'utilisateur affiché sans réponse possible serait un envoi apparent.
    @State private var envoiEnAttente: (texte: String, image: Data?)? = nil
    @State private var divulgationPresentee = false
    @EnvironmentObject var themeManager: ThemeManager
    @FocusState private var isFocused: Bool

    init(showsDismissButton: Bool = false) {
        self.showsDismissButton = showsDismissButton
    }

    var body: some View {
        NavigationStack {
            ZStack {
                if let activeConversationId, let conv = conversations.first(where: { $0.id == activeConversationId }) {
                    chatView(conversation: conv)
                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .trailing).combined(with: .opacity)))
                } else {
                    historyView
                        .transition(.asymmetric(insertion: .move(edge: .leading).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: activeConversationId)
            #if DEBUG
            .task { preparerLEcranFactice() }
            #endif
            // Sur la racine, et non sur l'une des deux vues que ce `ZStack`
            // échange : seule celle qui est affichée est montée, donc une feuille
            // accrochée à `historyView` ne peut pas s'ouvrir pendant qu'une
            // conversation est à l'écran. `sendMessage` lèverait bien
            // `divulgationPresentee`, et il ne se passerait rien.
            .sheet(isPresented: $divulgationPresentee) {
                AIDisclosureSheet { autorise in
                    let attente = envoiEnAttente
                    envoiEnAttente = nil
                    guard let attente else { return }
                    if autorise {
                        // La préférence vient d'être écrite par la feuille : le même
                        // appel repasse maintenant la garde.
                        sendMessage(attente.texte, imageData: attente.image)
                    } else {
                        // Refus : l'assistant n'a pas d'équivalent local, donc rien
                        // n'est inséré et l'indisponibilité est dite. Le bandeau
                        // vit dans `chatView`, donc le message se lit dans la
                        // conversation où l'envoi a été tenté.
                        //
                        // Le champ de saisie n'est PAS retouché : `sendMessage` est
                        // sorti avant de le vider, le texte y est donc toujours. La
                        // photo, elle, doit être remise — c'est le bouton d'envoi qui
                        // la met à nil juste après l'appel, sans savoir que l'envoi
                        // n'a pas eu lieu. Sans cette ligne, refuser coûterait à
                        // l'utilisateur la pièce jointe qu'il venait de choisir.
                        pendingImageData = attente.image
                        apiErrorMessage = NSLocalizedString("CHATBOT_ERROR_AI_DISABLED", comment: "")
                    }
                }
            }
        }
    }

    #if DEBUG
    /// `-mockScreen chat-photo` : une conversation ouverte, une photo en
    /// attente d'envoi, pour atteindre ses boutons en test d'interface.
    private func preparerLEcranFactice() {
        guard MockGarden.ecranDuChat == "chat-photo", activeConversationId == nil else { return }
        let conv = conversations.first ?? ChatConversation(title: NSLocalizedString("CHATBOT_NEW_CONVERSATION", comment: ""))
        if conversations.isEmpty {
            modelContext.insert(conv)
            try? modelContext.save()
        }
        activeConversationId = conv.id
        pendingImageData = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).pngData { contexte in
            UIColor.systemGreen.setFill()
            contexte.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }
    }
    #endif

    // MARK: - History

    private var historyView: some View {
        AppBackground {
            VStack(spacing: 0) {
                // Header matching HomeView style
                HStack(alignment: .top, spacing: ArboreDesign.Spacing.md) {
                    if showsDismissButton {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(ArboreFont.icon("xmark", size: 15, weight: .semibold, inside: 42))
                                .foregroundColor(ArboreDesign.Colors.textPrimary)
                                .frame(width: 42, height: 42)
                                .background(ArboreDesign.Colors.softSurface)
                                .clipShape(Circle())
                                .zoneDeToucherMinimale()
                        }
                        .buttonStyle(.plain)
                        .placeDuDessin(42)
                        .accessibilityLabel(NSLocalizedString("CHATBOT_CLOSE", comment: ""))
                        .accessibilityIdentifier("chat.close")
                    }

                    VStack(alignment: .leading, spacing: ArboreDesign.Spacing.xs) {
                        Text(NSLocalizedString("CHATBOT_TITLE", comment: ""))
                            .font(ArboreFont.scaled(size: 34, weight: .bold, design: .rounded))
                            .foregroundColor(ArboreDesign.Colors.textPrimary)

                        Text(NSLocalizedString("CHATBOT_HEADER_SUBTITLE", comment: ""))
                            .font(ArboreDesign.Typography.bodySmall)
                            .foregroundColor(ArboreDesign.Colors.textSecondary)
                    }

                    Spacer(minLength: ArboreDesign.Spacing.sm)

                    if !conversations.isEmpty {
                        Button {
                            let conv = ChatConversation(title: NSLocalizedString("CHATBOT_NEW_CONVERSATION", comment: ""))
                            modelContext.insert(conv)
                            activeConversationId = conv.id
                        } label: {
                            Image(systemName: "plus")
                                .font(ArboreFont.icon("plus", size: 18, weight: .semibold, inside: 42))
                                .foregroundColor(ArboreDesign.Colors.primaryGreen)
                                .frame(width: 42, height: 42)
                                .background(ArboreDesign.Colors.softSurface)
                                .clipShape(Circle())
                                .zoneDeToucherMinimale()
                        }
                        .buttonStyle(.plain)
                        .placeDuDessin(42)
                        .accessibilityLabel(NSLocalizedString("CHATBOT_NEW_CONVERSATION", comment: ""))
                        .accessibilityIdentifier("chat.new")
                    }
                }
                .padding(.horizontal, ArboreDesign.Spacing.screenHorizontal)
                .padding(.vertical, ArboreDesign.Spacing.md)

                if conversations.isEmpty {
                    emptyHistory
                } else {
                    conversationList
                }
            }
        }
        .navigationBarHidden(true)
        .alert(NSLocalizedString("CHATBOT_RENAME_TITLE", comment: ""), isPresented: .init(get: {
            conversationToRename != nil
        }, set: { newValue in
            if !newValue { conversationToRename = nil }
        })) {
            TextField(NSLocalizedString("CHATBOT_RENAME_PLACEHOLDER", comment: ""), text: $renameText)
            Button(NSLocalizedString("CHATBOT_CANCEL", comment: ""), role: .cancel) {
                conversationToRename = nil
            }
            Button(L10n.t("COMMON_OK")) {
                if let conv = conversationToRename, !renameText.trimmingCharacters(in: .whitespaces).isEmpty {
                    conv.title = renameText.trimmingCharacters(in: .whitespaces)
                    conv.updatedAt = Date()
                }
                conversationToRename = nil
            }
        } message: {
            Text(NSLocalizedString("CHATBOT_RENAME_PROMPT", comment: ""))
        }
    }

    // MARK: - Empty History

    private var emptyHistory: some View {
        VStack(spacing: ArboreDesign.Spacing.xl) {
            Spacer()

            Image(systemName: "bubble.left.and.text.bubble.right")
                .font(ArboreFont.icon("bubble.left.and.text.bubble.right", size: 34, weight: .semibold, inside: 64))
                .foregroundColor(ArboreDesign.Colors.primaryGreen)
                .frame(width: 64, height: 64)
                .background(ArboreDesign.Colors.softSurface)
                .clipShape(Circle())

            VStack(spacing: ArboreDesign.Spacing.xs) {
                Text(NSLocalizedString("CHATBOT_EMPTY_TITLE", comment: ""))
                    .font(ArboreDesign.Typography.sectionTitle)
                    .foregroundColor(ArboreDesign.Colors.textPrimary)

                Text(NSLocalizedString("CHATBOT_EMPTY_SUBTITLE", comment: ""))
                    .font(ArboreDesign.Typography.bodySmall)
                    .foregroundColor(ArboreDesign.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }

            Button {
                let conv = ChatConversation(title: NSLocalizedString("CHATBOT_NEW_CONVERSATION", comment: ""))
                modelContext.insert(conv)
                activeConversationId = conv.id
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "plus.circle.fill")
                        .font(ArboreFont.scaled(size: 16))
                    Text(NSLocalizedString("CHATBOT_NEW_CHAT", comment: ""))
                        .font(ArboreDesign.Typography.button)
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(ArboreDesign.Colors.primaryButton)
                .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, ArboreDesign.Spacing.xxl)

            Spacer()
        }
        .padding(.horizontal, ArboreDesign.Spacing.screenHorizontal)
    }

    // MARK: - Conversation List

    private var conversationList: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: ArboreDesign.Spacing.sm) {
                ForEach(conversations) { conv in
                    Button {
                        activeConversationId = conv.id
                    } label: {
                        HStack(spacing: ArboreDesign.Spacing.md) {
                            // Icon badge matching SettingsRow style
                            Image(systemName: "bubble.left.fill")
                                .font(ArboreFont.icon("bubble.left.fill", size: 15, weight: .semibold, inside: 42))
                                .foregroundColor(ArboreDesign.Colors.primaryGreen)
                                .frame(width: 42, height: 42)
                                .background(ArboreDesign.Colors.primaryGreen.opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous))

                            VStack(alignment: .leading, spacing: 4) {
                                Text(conv.title)
                                    .font(ArboreDesign.Typography.cardTitle)
                                    .foregroundColor(ArboreDesign.Colors.textPrimary)
                                    .lineLimit(1)

                                HStack(spacing: ArboreDesign.Spacing.xs) {
                                    Text(String(format: NSLocalizedString("CHATBOT_MESSAGE_COUNT_FORMAT", comment: ""), conv.messages.count))
                                        .font(ArboreDesign.Typography.caption)
                                        .foregroundColor(ArboreDesign.Colors.textSecondary)

                                    Text("·")
                                        .foregroundColor(ArboreDesign.Colors.textMuted)

                                    Text(conv.updatedAt.formatted(date: .abbreviated, time: .shortened))
                                        .font(ArboreDesign.Typography.caption)
                                        .foregroundColor(ArboreDesign.Colors.textMuted)
                                }
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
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
                        .shadow(color: ArboreDesign.Colors.shadow, radius: 6, x: 0, y: 2)
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            modelContext.delete(conv)
                        } label: {
                            Label(L10n.t("COMMON_DELETE"), systemImage: "trash")
                        }
                        Button {
                            conversationToRename = conv
                            renameText = conv.title
                        } label: {
                            Label(L10n.t("CHATBOT_RENAME_ACTION"), systemImage: "pencil")
                        }
                        .tint(ArboreDesign.Colors.primaryGreen)
                    }
                }
            }
            .padding(.horizontal, ArboreDesign.Spacing.screenHorizontal)
            .padding(.top, ArboreDesign.Spacing.xs)
            .padding(.bottom, 110)
        }
    }

    // MARK: - Chat View

    private func chatView(conversation: ChatConversation) -> some View {
        let sortedMessages = conversation.messages.sorted(by: { $0.timestamp < $1.timestamp })

        return AppBackground {
            VStack(spacing: 0) {
                // Top bar
                HStack(spacing: ArboreDesign.Spacing.sm) {
                    Button {
                        activeConversationId = nil
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(ArboreFont.icon("chevron.left", size: 14, weight: .bold, inside: 38))
                            .foregroundColor(ArboreDesign.Colors.textPrimary)
                            .frame(width: 38, height: 38)
                            .background(ArboreDesign.Colors.softSurface)
                            .clipShape(Circle())
                            .zoneDeToucherMinimale()
                    }
                    .buttonStyle(.plain)
                    .placeDuDessin(38)
                    .accessibilityLabel(L10n.t("COMMON_BACK"))
                    .accessibilityIdentifier("chat.back")

                    Spacer()

                    Text(conversation.title)
                        .font(ArboreDesign.Typography.cardTitle)
                        .foregroundColor(ArboreDesign.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Spacer()

                    // Balance spacer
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

                // Error banner
                if let error = apiErrorMessage {
                    HStack(spacing: ArboreDesign.Spacing.sm) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(ArboreFont.scaled(size: 14))
                            .foregroundColor(ArboreDesign.Colors.danger)

                        Text(error)
                            .font(ArboreDesign.Typography.caption)
                            .foregroundColor(ArboreDesign.Colors.danger)
                            .lineLimit(3)
                    }
                    .padding(ArboreDesign.Spacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(ArboreDesign.Colors.danger.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.small, style: .continuous))
                    .padding(.horizontal, ArboreDesign.Spacing.screenHorizontal)
                    .padding(.top, ArboreDesign.Spacing.xs)
                }

                if sortedMessages.isEmpty {
                    emptyChat
                        .safeAreaInset(edge: .bottom) {
                            bottomBar
                        }
                } else {
                    chatList(messages: sortedMessages)
                        .safeAreaInset(edge: .bottom) {
                            bottomBar
                        }
                }
            }
        }
        .navigationBarHidden(true)
    }

    // MARK: - Empty Chat

    private var emptyChat: some View {
        VStack(spacing: ArboreDesign.Spacing.md) {
            Spacer()

            Image(systemName: "leaf.fill")
                .font(ArboreFont.icon("leaf.fill", size: 28, weight: .semibold, inside: 56))
                .foregroundColor(ArboreDesign.Colors.primaryGreen)
                .frame(width: 56, height: 56)
                .background(ArboreDesign.Colors.primaryGreen.opacity(0.14))
                .clipShape(Circle())

            VStack(spacing: ArboreDesign.Spacing.xs) {
                Text(NSLocalizedString("CHATBOT_ASK_TITLE", comment: ""))
                    .font(ArboreDesign.Typography.sectionTitle)
                    .foregroundColor(ArboreDesign.Colors.textPrimary)

                Text(NSLocalizedString("CHATBOT_ASK_SUBTITLE", comment: ""))
                    .font(ArboreDesign.Typography.bodySmall)
                    .foregroundColor(ArboreDesign.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }

            // Suggestion chips
            VStack(spacing: ArboreDesign.Spacing.xs) {
                suggestionChip(NSLocalizedString("CHATBOT_SUGGESTION_WATERING", comment: ""))
                suggestionChip(NSLocalizedString("CHATBOT_SUGGESTION_DIAGNOSE", comment: ""))
                suggestionChip(NSLocalizedString("CHATBOT_SUGGESTION_BALCONY", comment: ""))
            }
            .padding(.top, ArboreDesign.Spacing.sm)

            Spacer()
        }
        .padding(.horizontal, ArboreDesign.Spacing.screenHorizontal)
    }

    private func suggestionChip(_ text: String) -> some View {
        Button {
            sendMessage(text)
        } label: {
            Text(text)
                .font(ArboreDesign.Typography.bodySmall)
                .foregroundColor(ArboreDesign.Colors.primaryGreen)
                .padding(.horizontal, ArboreDesign.Spacing.md)
                .frame(height: 40)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(ArboreDesign.Colors.softSurface)
                .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: ArboreDesign.Radius.button, style: .continuous)
                        .stroke(ArboreDesign.Colors.primaryGreen.opacity(0.25), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(isTyping)
    }

    // MARK: - Chat Messages List

    private func chatList(messages: [ChatMessage]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: ArboreDesign.Spacing.sm) {
                    ForEach(messages) { msg in
                        ChatBubble(message: msg)
                            .transition(.asymmetric(
                                insertion: .scale(scale: 0.9, anchor: .bottom).combined(with: .opacity).combined(with: .offset(y: 10)),
                                removal: .opacity
                            ))
                    }

                    if isTyping {
                        HStack {
                            TypingIndicator()
                                .padding(ArboreDesign.Spacing.sm)
                                .background(ArboreDesign.Colors.card)
                                .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous)
                                        .stroke(ArboreDesign.Colors.border, lineWidth: 1)
                                )
                            Spacer()
                        }
                        .padding(.horizontal, ArboreDesign.Spacing.md)
                        .id("typing")
                        .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .bottom)))
                    }
                }
                .padding(.vertical, ArboreDesign.Spacing.md)
            }
            .onChange(of: conversations.first(where: { $0.id == activeConversationId })?.messages.count ?? 0) { _, _ in
                withAnimation {
                    proxy.scrollTo("typing", anchor: .bottom)
                }
            }
        }
    }

    // MARK: - Bottom Bar

    private var bottomBar: some View {
        VStack(spacing: 0) {
            // Pending image preview
            if let imgData = pendingImageData, let uiImage = UIImage(data: imgData) {
                HStack(alignment: .top, spacing: ArboreDesign.Spacing.sm) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(NSLocalizedString("CHATBOT_PHOTO_SELECTED", comment: ""))
                            .font(ArboreDesign.Typography.caption)
                            .foregroundColor(ArboreDesign.Colors.textSecondary)
                        Text(NSLocalizedString("CHATBOT_PHOTO_HINT", comment: ""))
                            .font(ArboreDesign.Typography.caption)
                            .foregroundColor(ArboreDesign.Colors.textMuted)
                    }

                    Spacer()

                    Button {
                        pendingImageData = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(ArboreFont.icon("xmark", size: 12, weight: .bold, inside: 28))
                            .foregroundColor(ArboreDesign.Colors.textSecondary)
                            .frame(width: 28, height: 28)
                            .background(ArboreDesign.Colors.softSurface)
                            .clipShape(Circle())
                            .zoneDeToucherMinimale()
                    }
                    .buttonStyle(.plain)
                    .placeDuDessin(28)
                    .accessibilityLabel(NSLocalizedString("CHATBOT_REMOVE_PHOTO", comment: ""))
                    .accessibilityIdentifier("chat.photo.remove")
                }
                .padding(ArboreDesign.Spacing.sm)
                .background(ArboreDesign.Colors.softSurface)
                .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous))
                .padding(.horizontal, ArboreDesign.Spacing.md)
                .padding(.top, ArboreDesign.Spacing.sm)
            }

            HStack(spacing: ArboreDesign.Spacing.sm) {
                // Photo picker button
                PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                    Image(systemName: "camera.fill")
                        .font(ArboreFont.icon("camera.fill", size: 16, weight: .semibold, inside: 40))
                        .foregroundColor(isTyping ? ArboreDesign.Colors.textMuted : ArboreDesign.Colors.primaryGreen)
                        .frame(width: 40, height: 40)
                        .background(ArboreDesign.Colors.softSurface)
                        .clipShape(Circle())
                        .zoneDeToucherMinimale()
                }
                .placeDuDessin(40)
                .accessibilityLabel(NSLocalizedString("CHATBOT_ADD_PHOTO", comment: ""))
                .accessibilityIdentifier("chat.photo")
                .disabled(isTyping)
                .onChange(of: selectedPhotoItem) { _, newItem in
                    Task {
                        if let newItem,
                           let data = try? await newItem.loadTransferable(type: Data.self) {
                            await MainActor.run {
                                if let uiImage = UIImage(data: data),
                                   let compressed = Self.compressImage(uiImage, maxDimension: 800, quality: 0.7) {
                                    pendingImageData = compressed
                                } else {
                                    pendingImageData = data
                                }
                            }
                        }
                        await MainActor.run { selectedPhotoItem = nil }
                    }
                }

                // Text field
                HStack {
                    TextField(NSLocalizedString("CHATBOT_INPUT_PLACEHOLDER", comment: ""), text: $inputText)
                        .font(ArboreDesign.Typography.body)
                        .focused($isFocused)
                }
                .padding(.horizontal, ArboreDesign.Spacing.md)
                .frame(height: 44)
                .background(ArboreDesign.Colors.softSurface)
                .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.full, style: .continuous))

                // Send button
                Button {
                    let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
                    let hasText = !text.isEmpty
                    let hasImage = pendingImageData != nil
                    guard hasText || hasImage else { return }
                    sendMessage(hasText ? text : NSLocalizedString("CHATBOT_ANALYSE_THIS_PLANT", comment: ""), imageData: pendingImageData)
                    pendingImageData = nil
                } label: {
                    Image(systemName: "arrow.up")
                        .font(ArboreFont.scaled(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 40, height: 40)
                        .background(
                            (inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && pendingImageData == nil)
                            ? ArboreDesign.Colors.textMuted
                            : ArboreDesign.Colors.primaryButton
                        )
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled((inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && pendingImageData == nil) || isTyping)
            }
            .padding(.horizontal, ArboreDesign.Spacing.md)
            .padding(.vertical, ArboreDesign.Spacing.sm)

            // Avertissement sous la zone de saisie, où la convention le place :
            // visible sans masquer la conversation, et lu au moment où l'on
            // s'apprête à faire confiance à la réponse.
            Text(NSLocalizedString("AI_DISCLAIMER", comment: ""))
                .font(ArboreDesign.Typography.caption)
                .foregroundColor(ArboreDesign.Colors.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, ArboreDesign.Spacing.md)
                .padding(.bottom, ArboreDesign.Spacing.xs)
                .accessibilityAddTraits(.isStaticText)
        }
        .padding(.top, 40)
        .background(
            Rectangle()
                .fill(.regularMaterial)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.0),
                            .init(color: .black, location: 0.6)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .ignoresSafeArea()
        )
    }

    // MARK: - Helpers

    private static func compressImage(_ image: UIImage, maxDimension: CGFloat, quality: CGFloat) -> Data? {
        let size = image.size
        let ratio = min(maxDimension / size.width, maxDimension / size.height, 1.0)
        let newSize = CGSize(width: size.width * ratio, height: size.height * ratio)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
        return resized.jpegData(compressionQuality: quality)
    }

    // MARK: - Send Message

    private func sendMessage(_ text: String, imageData: Data? = nil) {
        guard let conv = conversations.first(where: { $0.id == activeConversationId }) else { return }

        // Première utilisation : on dit ce qui part et à qui, puis on demande,
        // AVANT d'insérer le message et a fortiori de l'envoyer (5.1.1(i)).
        // L'interception est ici, au seuil de la fonction, et non plus bas
        // devant l'appel réseau : plus bas, le tour de l'utilisateur serait déjà
        // affiché et la conversation porterait la trace d'un envoi qui n'a pas eu
        // lieu.
        guard AIProcessingPreference.divulgationFaite else {
            envoiEnAttente = (text, imageData)
            divulgationPresentee = true
            return
        }

        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            let userMsg = ChatMessage(content: text, isUser: true, imageData: imageData)
            userMsg.conversation = conv
            modelContext.insert(userMsg)

            if conv.messages.count <= 1 {
                let prefix = String(text.prefix(40))
                conv.title = prefix + (text.count > 40 ? "..." : "")
            }
            conv.updatedAt = Date()

            inputText = ""
            isFocused = false
            apiErrorMessage = nil

            isTyping = true
        }
        let historyMessages = conv.messages
            .sorted(by: { $0.timestamp < $1.timestamp })
            .dropLast()

        // Réglage éteint : rien ne part. L'assistant n'a pas d'équivalent local
        // — contrairement au scan santé, qui se rabat sur la colorimétrie — donc
        // il s'efface au lieu de se dégrader (#549).
        guard AIProcessingPreference.estAutorise else {
            isTyping = false
            apiErrorMessage = NSLocalizedString("CHATBOT_ERROR_AI_DISABLED", comment: "")
            return
        }

        Task {
            do {
                let service = LLMService()
                let reply = try await service.sendMessage(
                    history: historyMessages.map { MessageDTO(content: $0.content, isUser: $0.isUser) },
                    newMessage: text,
                    imageData: imageData
                )
                await MainActor.run {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                        let botMsg = ChatMessage(content: reply, isUser: false)
                        botMsg.conversation = conv
                        modelContext.insert(botMsg)
                        conv.updatedAt = Date()
                        isTyping = false
                    }
                }
            } catch LLMError.noAPIKey {
                await MainActor.run {
                    isTyping = false
                    apiErrorMessage = NSLocalizedString("CHATBOT_ERROR_UNAVAILABLE", comment: "")
                }
            } catch LLMError.blocked {
                await MainActor.run {
                    isTyping = false
                    apiErrorMessage = NSLocalizedString("CHATBOT_ERROR_BLOCKED", comment: "")
                }
            } catch LLMError.invalidResponse {
                await MainActor.run {
                    isTyping = false
                    apiErrorMessage = NSLocalizedString("CHATBOT_ERROR_INVALID", comment: "")
                }
            // La cause sous-jacente n'est plus liée : depuis #549 le message
            // rendu est générique et ne nomme aucun prestataire, donc rien ne
            // la consomme. La branche reste pour distinguer ce cas du catch-all.
            } catch LLMError.requestFailed {
                await MainActor.run {
                    isTyping = false
                    apiErrorMessage = NSLocalizedString("CHATBOT_ERROR_GENERIC", comment: "")
                }
            } catch {
                await MainActor.run {
                    isTyping = false
                    apiErrorMessage = NSLocalizedString("CHATBOT_ERROR_GENERIC", comment: "")
                }
            }
        }
    }
}

// MARK: - DTO pour le backend d'IA (léger, hors SwiftData)

struct MessageDTO {
    let content: String
    let isUser: Bool
}

// MARK: - Chat Bubble

struct ChatBubble: View {
    let message: ChatMessage

    var body: some View {
        HStack(alignment: .bottom, spacing: ArboreDesign.Spacing.xs) {
            if message.isUser {
                Spacer(minLength: 50)
            } else {
                // Bot avatar
                Image(systemName: "leaf.fill")
                    .font(ArboreFont.icon("leaf.fill", size: 12, weight: .semibold, inside: 28))
                    .foregroundColor(ArboreDesign.Colors.primaryGreen)
                    .frame(width: 28, height: 28)
                    .background(ArboreDesign.Colors.primaryGreen.opacity(0.14))
                    .clipShape(Circle())
            }

            VStack(alignment: message.isUser ? .trailing : .leading, spacing: 6) {
                // Display image if present
                if let imageData = message.imageData, let uiImage = UIImage(data: imageData) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 200, maxHeight: 200)
                        .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.medium, style: .continuous))
                }

                if !message.content.isEmpty {
                    Text(message.content)
                        .font(ArboreDesign.Typography.body)
                        .foregroundColor(message.isUser ? .white : ArboreDesign.Colors.textPrimary)
                }
            }
            .padding(ArboreDesign.Spacing.sm)
            .background(
                message.isUser
                ? ArboreDesign.Colors.primaryButton
                : ArboreDesign.Colors.card
            )
            .clipShape(RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous))
            .overlay(
                Group {
                    if !message.isUser {
                        RoundedRectangle(cornerRadius: ArboreDesign.Radius.large, style: .continuous)
                            .stroke(ArboreDesign.Colors.border, lineWidth: 1)
                    }
                }
            )
            .shadow(color: message.isUser ? .clear : ArboreDesign.Colors.shadow, radius: 4, x: 0, y: 2)

            if !message.isUser {
                Spacer(minLength: 50)
            }
        }
        .padding(.horizontal, ArboreDesign.Spacing.md)
    }
}

// MARK: - Typing Indicator

struct TypingIndicator: View {
    @State private var dotCount = 0
    let timer = Timer.publish(every: 0.4, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "leaf.fill")
                .font(ArboreFont.scaled(size: 10))
                .foregroundColor(ArboreDesign.Colors.primaryGreen)

            HStack(spacing: 5) {
                ForEach(0..<3) { i in
                    Circle()
                        .fill(ArboreDesign.Colors.primaryGreen)
                        .frame(width: 7, height: 7)
                        .opacity(i < dotCount ? 1 : 0.25)
                        .animation(.easeInOut(duration: 0.3), value: dotCount)
                }
            }
        }
        .onReceive(timer) { _ in
            dotCount = dotCount % 3 + 1
        }
    }
}
