import SwiftUI
import UIKit

/// Account details and sign-out, opened from the profile button on every tab.
struct AccountView: View {
    @Environment(AuthModel.self) private var auth
    @Environment(\.dismiss) private var dismiss

    @State private var currentIcon = AppIconChoice(alternateIconName: UIApplication.shared.alternateIconName)

    var body: some View {
        NavigationStack {
            List {
                if let email = auth.signedInUser?.email {
                    Section {
                        ValueRow(title: "Email") { Text(email) }
                    }
                }
                Section {
                    NavigationLink {
                        AppIconPicker(current: $currentIcon)
                    } label: {
                        HStack(spacing: 12) {
                            AppIconPreview(choice: currentIcon, size: 30)
                            Text("App Icon")
                        }
                    }
                }
                Section {
                    Link("Privacy Policy", destination: APIClient.productionBaseURL.appending(path: "privacy"))
                    Link("Support", destination: APIClient.productionBaseURL.appending(path: "support"))
                }
                Section {
                    NavigationLink("Delete Account") { DeleteAccountView() }
                } footer: {
                    Text("Removes your account and everything in it.").footerStyle()
                }
                Section {
                    Button("Sign Out", role: .destructive) {
                        dismiss()
                        auth.signOut()
                    }
                }
            }
            .tint(Brand.accent)
            .navigationTitle("Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                }
            }
        }
    }
}

/// The profile button that opens `AccountView`. Add it to each tab's root toolbar.
struct AccountToolbarItem: ToolbarContent {
    @State private var isShowingAccount = false

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button("Account", systemImage: "person.crop.circle") {
                isShowingAccount = true
            }
            .sheet(isPresented: $isShowingAccount) {
                AccountView()
            }
        }
    }
}

#Preview {
    AccountView().environment(AuthModel(tokens: InMemoryTokenStore()))
}
