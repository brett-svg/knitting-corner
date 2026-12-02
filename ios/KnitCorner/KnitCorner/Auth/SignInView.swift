import SwiftUI
import UIKit

/// Sign in to an existing account, or create one.
struct SignInView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case signIn = "Sign In"
        case createAccount = "Create Account"
        var id: Self { self }
    }

    private enum Field { case email, password, invite }

    @Environment(AuthModel.self) private var auth
    @State private var mode = Mode.signIn
    @State private var email = ""
    @State private var password = ""
    @State private var invite = ""
    @State private var isWorking = false
    @State private var errorMessage: String?
    @FocusState private var focus: Field?

    /// What's missing from the form, or nil when it's ready to send. The button stays tappable
    /// and shows this instead of sitting grayed out with no explanation.
    private var problem: String? {
        if !email.contains("@") { return String(localized: "Enter your email address.") }
        if password.isEmpty { return String(localized: "Enter your password.") }
        if mode == .createAccount && password.count < 8 {
            return String(localized: "Use at least 8 characters for your password.")
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    BrandHeader()
                }
                .listRowBackground(Color.clear)

                Section {
                    Picker("Mode", selection: $mode) {
                        ForEach(Mode.allCases) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                Section {
                    TextField("Email", text: $email)
                        .textContentType(PasswordAutofill.hint(.username))
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focus, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { focus = .password }

                    SecureField("Password", text: $password)
                        .textContentType(PasswordAutofill.hint(mode == .signIn ? .password : .newPassword))
                        .focused($focus, equals: .password)
                        .submitLabel(mode == .createAccount ? .next : .go)
                        .onSubmit { if mode == .createAccount { focus = .invite } else { submit() } }
                } footer: {
                    if mode == .createAccount {
                        Text("Use at least 8 characters.").footerStyle()
                    }
                }

                if mode == .createAccount {
                    Section {
                        TextField("Invite code", text: $invite)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .font(.body.monospaced())
                            .focused($focus, equals: .invite)
                            .submitLabel(.go)
                            .onSubmit(submit)
                    } footer: {
                        Text("\(Brand.appName) is invite-only for now. Enter the code you were given, like ABCD-EFGH.").footerStyle()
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
                            Text(LocalizedStringKey(mode.rawValue)).bold()
                            Spacer()
                        }
                    }
                    .disabled(isWorking)
                    .accessibilityIdentifier("submit")
                }
            }
            .onChange(of: mode) { errorMessage = nil }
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
                switch mode {
                case .signIn: try await auth.signIn(email: email, password: password)
                case .createAccount:
                    let code = invite.trimmingCharacters(in: .whitespaces)
                    try await auth.signUp(email: email, password: password, invite: code.isEmpty ? nil : code)
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// App name and tagline in the brand gradient.
private struct BrandHeader: View {
    var body: some View {
        VStack(spacing: 8) {
            AppIconPreview(choice: AppIconChoice(alternateIconName: UIApplication.shared.alternateIconName),
                           size: 88)
            Text(Brand.appName)
                .font(.largeTitle.bold())
            Text("Your yarn, patterns, and projects in one place.")
                .font(.subheadline)
                // .secondary is about 3:1 on the grouped background; this keeps a softer
                // look while staying above the 4.5:1 minimum in light and dark.
                .foregroundStyle(.primary.opacity(0.75))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

#Preview {
    SignInView()
        .environment(AuthModel(tokens: InMemoryTokenStore()))
}

/// Password autofill hints. The App Store build always uses them. A DEBUG build launched with
/// `-noPasswordAutofill` (the App Review walkthrough on a real iPhone) drops them, because the
/// strong-password sheet otherwise takes over the field after the first typed character.
enum PasswordAutofill {
    static let isEnabled: Bool = {
        #if DEBUG
        return !CommandLine.arguments.contains("-noPasswordAutofill")
        #else
        return true
        #endif
    }()

    static func hint(_ type: UITextContentType) -> UITextContentType? {
        isEnabled ? type : nil
    }
}
