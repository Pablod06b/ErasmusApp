import SwiftUI
import PhotosUI

struct GroupChatView: View {
    let group: SocialGroup
    @ObservedObject var chatManager = ChatManager.shared
    @ObservedObject var groupManager = GroupManager.shared
    @EnvironmentObject var authManager: FirebaseAuthManager
    @State private var newMessageText = ""
    
    var body: some View {
        VStack(spacing: 0) {
            // Messages list
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(chatManager.messages) { message in
                        let isFromCurrentUser = message.senderId == (authManager.currentUser?.id ?? "")
                        // Find sender profile
                        let senderProfile = groupManager.groupMembers.first { $0.id == message.senderId }
                        
                        HStack {
                            if isFromCurrentUser { Spacer(minLength: 50) }
                            
                            VStack(alignment: isFromCurrentUser ? .trailing : .leading, spacing: 2) {
                                // Show sender name if not me
                                if !isFromCurrentUser {
                                    Text(senderProfile?.displayName ?? "Usuario")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                        .padding(.leading, 12)
                                }
                                
                                if message.type == .image, let url = URL(string: message.content) {
                                    CachedAsyncImage(url: url) { img in
                                        img.resizable().scaledToFill()
                                    } placeholder: {
                                        RoundedRectangle(cornerRadius: 18)
                                            .fill(Color.gray.opacity(0.15))
                                            .overlay(ProgressView())
                                    }
                                    .frame(maxWidth: 220, maxHeight: 300)
                                    .clipShape(RoundedRectangle(cornerRadius: 18))
                                } else {
                                    Text(message.content)
                                        .font(.body)
                                        .foregroundColor(isFromCurrentUser ? .white : .primary)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(
                                            RoundedRectangle(cornerRadius: 18)
                                                .fill(isFromCurrentUser ?
                                                    AnyShapeStyle(LinearGradient(colors: [.blue, .purple], startPoint: .leading, endPoint: .trailing)) :
                                                    AnyShapeStyle(Color.gray.opacity(0.15))
                                                )
                                        )
                                }
                                
                                Text(message.timestamp, style: .time)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .padding(.horizontal, 4)
                            }
                            
                            if !isFromCurrentUser { Spacer(minLength: 50) }
                        }
                        .id(message.id)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .onAppear {
                chatManager.startListeningToGroupMessages(groupId: group.id)
                // We ensure members are fetched so we can map names
                if groupManager.groupMembers.isEmpty {
                    Task { await groupManager.fetchMembers() }
                }
            }
            .onDisappear {
                chatManager.stopListeningToMessages()
            }
            
            // Message input (Reused from ChatView if public or replicated)
            GroupMessageInputView(
                messageText: $newMessageText,
                onSend: sendMessage,
                onPickImage: { image in
                    Task { await chatManager.sendGroupImageMessage(groupId: group.id, image: image) }
                }
            )
        }
    }

    private func sendMessage() {
        let text = newMessageText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        newMessageText = ""
        Task {
            await chatManager.sendGroupMessage(groupId: group.id, content: text)
        }
    }
}

// Replicated Input View to avoid scope issues if ChatView input is tight
struct GroupMessageInputView: View {
    @Binding var messageText: String
    let onSend: () -> Void
    var onPickImage: ((UIImage) -> Void)? = nil

    @State private var photoItem: PhotosPickerItem? = nil
    @State private var isUploadingImage = false

    var body: some View {
        HStack(spacing: 12) {
            HStack {
                TextField("Mensaje al grupo...", text: $messageText, axis: .vertical)
                    .lineLimit(1...4)

                if onPickImage != nil {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Image(systemName: isUploadingImage ? "circle.dotted" : "photo")
                            .foregroundColor(isUploadingImage ? .secondary : .blue)
                    }
                    .disabled(isUploadingImage)
                    .onChange(of: photoItem) { item in
                        Task {
                            guard let item = item,
                                  let data = try? await item.loadTransferable(type: Data.self),
                                  let img = UIImage(data: data) else { return }
                            await MainActor.run { isUploadingImage = true }
                            onPickImage?(img)
                            await MainActor.run {
                                photoItem = nil
                                isUploadingImage = false
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.gray.opacity(0.15))
            .cornerRadius(20)

            Button(action: onSend) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
                    .foregroundColor(messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .secondary : .blue)
            }
            .disabled(messageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.gray.opacity(0.05))
    }
}
