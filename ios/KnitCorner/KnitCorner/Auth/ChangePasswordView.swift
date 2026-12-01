import SwiftUI

/// Shown when the account has a temporary password. The server blocks every other
/// request until it's replaced.
struct ChangePasswordView: View {
    let email: String

    private enum Field { case current, new, confirm }

    @Environment(AuthModel.self) private var auth
    @State private var current = ""
    @State private var new = ""
    @State private var confirm = ""
    @State private var isWorking = false
    @State private var errorMessage: String?
    @FocusState private var focus: Field?

    private var mismatch: Bool { !confirm.isEmpty && new != confirm }
    /// What's missing from the form, or nil when it's ready to send.
    private var problem: String? {
        if current.isEmpty { return String(localized: "Enter your temporary password.") }
        if new.count < 8 { return String(localized: "Use at least 8 characters for your new password.") }
        if new != confirm { return String(localized: "The passwords don't match.") }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    // The hidden username field lets Password AutoFill save the new password
                    // under the right account.
                    TextField("Email", text: .constant(email))
                        .textContentType(.username)
                        .disabled(true)
                        .foregroundStyle(.secondary)
                    SecureField("Temporary password", text: $current)
                        .textContentType(.password)
                        .focused($focus, equals: .current)
                        .submitLabel(.next)
                        .onSubmit { focus = .new }
                } header: {
                    Text("Choose a new password to finish setting up your account.")
                        .textCase(nil)
                }

                Section {
                    SecureField("New password", text: $new)
                        .textContentType(.newPassword)
                        .focused($focus, equals: .new)
                        .submitLabel(.next)
                        .onSubmit { focus = .confirm }
                    SecureField("Confirm new password", text: $confirm)
                        .textContentType(.newPassword)
                        .focused($focus, equals: .confirm)
                        .submitLabel(.go)
                        .onSubmit(submit)
                } footer: {
                    if mismatch {
                        ErrorRow(message: String(localized: "The passwords don't match."))
                    } else {
                        Text("Use at least 8 characters.").footerStyle()
                    }
                }

                if let errorMessage {
                    Section {
                        ErrorRow(message: errorMessage)
                    }
                }

                Section {
                    Button(action: submit) {
                        HStack {
                            Spacer()
                            if isWorking { ProgressView().padding(.trailing, 4) }
                            Text("Save Password").bold()
                            Spacer()
                        }
                    }
                    .disabled(isWorking)
                }
            }
            .navigationTitle("New Password")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Sign Out") { auth.signOut() }
                }
            }
        }
    }

    private func submit() {
        guard !isWorking else { return }
        if let problem {
            errorMessage = problem
            return
        }
        focus = nil
        isWorking = true
        errorMessage = nil
        Task {
            defer { isWorking = false }
            do {
                try await auth.changePassword(current: current, new: new)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

#Preview {
    ChangePasswordView(email: "knitter@example.com")
        .environment(AuthModel(tokens: InMemoryTokenStore()))
}
