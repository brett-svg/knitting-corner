import SwiftUI

extension APIClient {
    /// Permanently deletes the account and everything in it (yarn, projects, patterns, photos, PDFs).
    func deleteAccount(password: String) async throws {
        struct Body: Encodable { let password: String }
        try await sendExpectingOK("DELETE", "api/me", body: Body(password: password))
    }
}

/// Delete Account: confirms with the password, then removes the account on the server and
/// signs out, which wipes everything cached on the phone. Apple requires this for apps with sign-up.
struct DeleteAccountView: View {
    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var isConfirming = false
    @State private var isDeleting = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                Text("This permanently deletes your \(Brand.appName) account and everything in it: your stash, projects, patterns, photos and PDFs, on this iPhone and on the website. It can't be undone.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let errorMessage {
                Section { ErrorRow(message: errorMessage) }
            }
            Section {
                SecureField("Password", text: $password)
                    .textContentType(PasswordAutofill.hint(.password))
                    .submitLabel(.done)
            } header: {
                SectionHeader("Confirm with Your Password")
            }
            Section {
                Button(role: .destructive) {
                    if password.isEmpty {
                        errorMessage = String(localized: "Enter your password to confirm.")
                    } else {
                        isConfirming = true
                    }
                } label: {
                    HStack {
                        Spacer()
                        if isDeleting { ProgressView().padding(.trailing, 4) }
                        Text("Delete Account").bold()
                        Spacer()
                    }
                }
                .disabled(isDeleting)
                .accessibilityIdentifier("deleteAccount")
            }
        }
        .navigationTitle("Delete Account")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete your account for good?", isPresented: $isConfirming, titleVisibility: .visible) {
            Button("Delete Everything", role: .destructive) { Task { await delete() } }
        } message: {
            Text("Your stash, projects and patterns will be gone.")
        }
    }

    private func delete() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await auth.api.deleteAccount(password: password)
            password = ""
            dismiss()
            auth.signOut()  // RootView then wipes the phone's caches.
        } catch APIError.server(status: 403, _) {
            errorMessage = String(localized: "That password isn't right.")
        } catch {
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }
}
