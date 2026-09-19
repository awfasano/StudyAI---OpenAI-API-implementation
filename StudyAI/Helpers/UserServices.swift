import Foundation
import UIKit
import FirebaseAuth
import FirebaseFirestore

let UserService = _UserService()

extension Notification.Name {
    static let studyAIUserDidChange = Notification.Name("StudyAIUserDidChange")
}

protocol reloadUserDelegate: AnyObject {
    func reload()
}

final class _UserService {
    var user = User()
    let auth = Auth.auth()
    let db = Firestore.firestore()
    var userListener: ListenerRegistration?
    var currentUser = Auth.auth().currentUser
    weak var delegate: reloadUserDelegate?
    private var loadID = UUID()

    func reset() {
        loadID = UUID()
        userListener?.remove()
        userListener = nil
        currentUser = nil
        user = User()
        DocumentService.reset()
        publishChange()
    }

    func getCurrentUser() {
        guard let authUser = auth.currentUser else {
            reset()
            return
        }
        if user.id != authUser.uid {
            reset()
            // The authenticated UID remains authoritative even if the profile is
            // still being created, offline, or missing the legacy uid field.
            user = User(id: authUser.uid, email: authUser.email ?? "")
            publishChange()
        }
        currentUser = authUser
        userListener?.remove()
        loadID = UUID()
        let requestID = loadID
        userListener = db.collection("users").document(authUser.uid).addSnapshotListener { [weak self] snapshot, error in
            guard let self, self.loadID == requestID,
                  self.auth.currentUser?.uid == authUser.uid,
                  error == nil, let data = snapshot?.data() else { return }
            self.user = User(data: data)
            self.user.id = authUser.uid
            self.currentUser = authUser
            self.publishChange()
        }
    }

    private func publishChange() {
        delegate?.reload()
        NotificationCenter.default.post(name: .studyAIUserDidChange, object: nil)
    }

    func getCurrentUserSetRoot(x: CGFloat, y: CGFloat) {
        getCurrentUser()
        guard !AIcademyRuntime.usesSwiftUIRoot, let authUser = auth.currentUser else { return }
        let indicator = Indicator()
        indicator.showIndicator()
        // A one-time read cannot over-release the dispatch group on profile changes,
        // which the former snapshot listener used to do during sign-in.
        let requestID = loadID
        db.collection("users").document(authUser.uid).getDocument { [weak self] snapshot, _ in
            indicator.hideIndicator {
                guard let self, self.loadID == requestID, self.auth.currentUser?.uid == authUser.uid,
                      let data = snapshot?.data() else { return }
                self.user = User(data: data)
                self.user.id = authUser.uid
                self.publishChange()
                let controller = UIStoryboard(name: "Main", bundle: nil).instantiateViewController(withIdentifier: "MainVC")
                UIWindow.key?.rootViewController = controller
                UIWindow.key?.makeKeyAndVisible()
            }
        }
    }
}
