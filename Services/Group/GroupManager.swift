import Foundation
import FirebaseFirestore
import FirebaseAuth

@MainActor
class GroupManager: ObservableObject {
    static let shared = GroupManager()
    
    @Published var currentGroup: SocialGroup?
    @Published var isLoading = false
    @Published var error: String?
    
    @Published var groupMembers: [UserProfile] = []

    private let db = Firestore.firestore()
    private var groupListener: ListenerRegistration?

    private init() {}

    // MARK: - Realtime listener (tareas, calendario, miembros)
    func startListeningToGroup(groupId: String) {
        groupListener?.remove()
        groupListener = db.collection("groups").document(groupId)
            .addSnapshotListener { [weak self] snapshot, error in
                guard let self = self else { return }
                guard let snapshot = snapshot, snapshot.exists else {
                    // El grupo se borró o el usuario salió
                    if error == nil { self.currentGroup = nil }
                    return
                }
                if let group = try? snapshot.data(as: SocialGroup.self) {
                    self.currentGroup = group
                }
            }
    }

    func stopListeningToGroup() {
        groupListener?.remove()
        groupListener = nil
    }
    
    // MARK: - Join Group
    func joinGroup(code: String) async -> Bool {
        isLoading = true
        error = nil
        
        guard let currentUserId = Auth.auth().currentUser?.uid else {
            self.error = "No authenticated user"
            isLoading = false
            return false
        }
        
        let cleanCode = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        
        do {
            let snapshot = try await db.collection("groups")
                .whereField("inviteCode", isEqualTo: cleanCode)
                .limit(to: 1)
                .getDocuments()
            
            if let doc = snapshot.documents.first {
                var group = try doc.data(as: SocialGroup.self)
                // Add user to memberIds if not already there
                if !group.memberIds.contains(currentUserId) {
                    try await db.collection("groups").document(doc.documentID).updateData([
                        "memberIds": FieldValue.arrayUnion([currentUserId])
                    ])
                    group.memberIds.append(currentUserId)
                }
                
                // Update local currentUser Profile as well to link them to the group
                try await db.collection("users").document(currentUserId).updateData([
                    "groupIds": FieldValue.arrayUnion([group.id])
                ])
                
                self.currentGroup = group
                startListeningToGroup(groupId: group.id)
                isLoading = false
                return true
            } else {
                self.error = "Código inválido o grupo no encontrado"
                isLoading = false
                return false
            }
        } catch {
            self.error = error.localizedDescription
            isLoading = false
            return false
        }
    }
    
    // MARK: - (Legacy overload kept for backward compat)
    func createGroup(name: String, code: String) async -> Bool {
        return await createGroup(name: name, code: code, groupType: .erasmus, city: "")
    }
    
    // MARK: - Leave Group
    func leaveGroup() async -> Bool {
        isLoading = true
        error = nil
        
        guard let currentUserId = Auth.auth().currentUser?.uid, let groupId = currentGroup?.id else {
            self.error = "No grupo o usuario activo"
            isLoading = false
            return false
        }
        
        do {
            // Remove user from group
            try await db.collection("groups").document(groupId).updateData([
                "memberIds": FieldValue.arrayRemove([currentUserId])
            ])
            
            // Remove group from user
            try await db.collection("users").document(currentUserId).updateData([
                "groupIds": FieldValue.arrayRemove([groupId])
            ])
            
            stopListeningToGroup()
            self.currentGroup = nil
            self.groupMembers = []
            isLoading = false
            return true
        } catch {
            self.error = error.localizedDescription
            isLoading = false
            return false
        }
    }
    
    // MARK: - Fetch User Group
    func fetchUserGroup() async {
        guard let currentUserId = Auth.auth().currentUser?.uid else { return }
        isLoading = true
        do {
            let snapshot = try await db.collection("groups")
                .whereField("memberIds", arrayContains: currentUserId)
                .limit(to: 1)
                .getDocuments()
            
            if let doc = snapshot.documents.first {
                self.currentGroup = try doc.data(as: SocialGroup.self)
                // Escucha en tiempo real cambios (tareas, calendario, miembros)
                startListeningToGroup(groupId: doc.documentID)
            } else {
                self.currentGroup = nil
                stopListeningToGroup()
            }
        } catch {
            print("Error fetching user group: \(error)")
        }
        isLoading = false
    }
    
    // MARK: - Fetch Members
    func fetchMembers() async {
        guard let memberIds = currentGroup?.memberIds, !memberIds.isEmpty else {
            DispatchQueue.main.async { self.groupMembers = [] }
            return
        }
        
        do {
            // Only fetching up to 10 for safety here, a real app might chunk this
            let chunks = memberIds.chunked(into: 10)
            var allMembers: [UserProfile] = []
            
            for chunk in chunks {
                let snapshot = try await db.collection("users")
                    .whereField(FieldPath.documentID(), in: chunk)
                    .getDocuments()
                
                let members = snapshot.documents.compactMap { doc -> UserProfile? in
                    var user = try? doc.data(as: UserProfile.self)
                    if user != nil {
                        user?.id = doc.documentID
                    }
                    return user
                }
                allMembers.append(contentsOf: members)
            }
            
            let finalMembers = allMembers
            DispatchQueue.main.async {
                self.groupMembers = finalMembers
            }
        } catch {
            print("Error fetching group members: \(error)")
        }
    }
    
    // MARK: - Tasks

    func addTask(title: String) {
        guard var group = currentGroup else { return }
        let task = GroupTask(title: title)
        group.tasks.append(task)
        currentGroup = group
        saveGroupLocally(group)
    }

    func updateTask(_ task: GroupTask) {
        guard var group = currentGroup,
              let index = group.tasks.firstIndex(where: { $0.id == task.id }) else { return }
        group.tasks[index] = task
        currentGroup = group
        saveGroupLocally(group)
    }

    func deleteTask(id: String) {
        guard var group = currentGroup else { return }
        group.tasks.removeAll { $0.id == id }
        currentGroup = group
        saveGroupLocally(group)
    }

    // MARK: - Calendar Events

    func addCalendarEvent(title: String, date: Date, description: String, createdBy: String) {
        guard var group = currentGroup else { return }
        let event = GroupCalendarEvent(title: title, date: date, description: description, createdBy: createdBy)
        group.calendarEvents.append(event)
        group.calendarEvents.sort { $0.date < $1.date }
        currentGroup = group
        saveGroupLocally(group)
    }

    func deleteCalendarEvent(id: String) {
        guard var group = currentGroup else { return }
        group.calendarEvents.removeAll { $0.id == id }
        currentGroup = group
        saveGroupLocally(group)
    }

    // MARK: - Create Group (with type)
    func createGroup(name: String, code: String, groupType: GroupType = .erasmus, city: String = "") async -> Bool {
        isLoading = true
        error = nil

        guard let currentUserId = Auth.auth().currentUser?.uid else {
            self.error = "No authenticated user"
            isLoading = false
            return false
        }

        let destination = city.isEmpty ? "General" : city
        let newGroup = SocialGroup(
            id: UUID().uuidString,
            name: name,
            description: "Grupo \(groupType.rawValue)",
            city: destination,
            inviteCode: code,
            ownerId: currentUserId,
            memberIds: [currentUserId],
            memberRoles: [currentUserId: GroupRole.admin.rawValue],
            groupType: groupType
        )

        do {
            try db.collection("groups").document(newGroup.id).setData(from: newGroup)
            try await db.collection("users").document(currentUserId).updateData([
                "groupIds": FieldValue.arrayUnion([newGroup.id])
            ])
            self.currentGroup = newGroup
            startListeningToGroup(groupId: newGroup.id)
            isLoading = false
            return true
        } catch {
            self.error = error.localizedDescription
            isLoading = false
            return false
        }
    }

    // MARK: - Private helpers

    private func saveGroupLocally(_ group: SocialGroup) {
        // Persist tasks and calendar events to Firebase
        guard let groupId = currentGroup?.id else { return }
        do {
            let tasksData = try group.tasks.map { task -> [String: Any] in
                return [
                    "id": task.id,
                    "title": task.title,
                    "isDone": task.isDone,
                    "assignedTo": task.assignedTo as Any,
                    "createdAt": Timestamp(date: task.createdAt)
                ]
            }
            let eventsData = try group.calendarEvents.map { event -> [String: Any] in
                return [
                    "id": event.id,
                    "title": event.title,
                    "date": Timestamp(date: event.date),
                    "description": event.description,
                    "createdBy": event.createdBy
                ]
            }
            Task {
                try? await db.collection("groups").document(groupId).updateData([
                    "tasks": tasksData,
                    "calendarEvents": eventsData
                ])
            }
        } catch {
            print("Error saving group data: \(error)")
        }
    }

    // MARK: - Reset State
    func reset() {
        stopListeningToGroup()
        self.currentGroup = nil
        self.groupMembers = []
    }
}

extension Array {
    func chunked(into size: Int) -> [[Element]] {
        return stride(from: 0, to: count, by: size).map {
            Array(self[$0 ..< Swift.min($0 + size, count)])
        }
    }
}
