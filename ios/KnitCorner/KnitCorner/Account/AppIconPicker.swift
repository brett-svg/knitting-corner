import SwiftUI
import UIKit

/// The app's Home Screen icons. `Rainbow` is the main icon (`AppIcon`); the rest are
/// "alternate icons": extra icon sets in the asset catalog, listed in the build setting
/// `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`, that the app can switch to at runtime.
enum AppIconChoice: String, CaseIterable, Identifiable {
    case rainbow = "Rainbow"
    case gold = "Gold"
    case berry = "Berry"
    case forest = "Forest"
    case sunset = "Sunset"
    case lavender = "Lavender"

    var id: Self { self }

    /// The icon set's name to pass to `setAlternateIconName`; nil means the main icon.
    var alternateIconName: String? {
        self == .rainbow ? nil : "AppIcon-\(rawValue)"
    }

    /// A small copy of the icon in the asset catalog. Icon sets themselves can't be shown as images.
    var previewImageName: String { "IconPreview-\(rawValue)" }

    var title: LocalizedStringKey { LocalizedStringKey(rawValue) }

    init(alternateIconName name: String?) {
        self = Self.allCases.first { $0.alternateIconName == name } ?? .rainbow
    }
}

/// Lets the person pick which icon Knit Corner shows on the Home Screen.
struct AppIconPicker: View {
    @Binding var current: AppIconChoice
    @State private var errorMessage: String?

    var body: some View {
        List {
            if let errorMessage {
                Section { ErrorRow(message: errorMessage) }
            }
            Section {
                ForEach(AppIconChoice.allCases) { choice in
                    Button {
                        Task { await select(choice) }
                    } label: {
                        HStack(spacing: 16) {
                            AppIconPreview(choice: choice, size: 60)
                            Text(choice.title)
                                .foregroundStyle(Color.primary)
                            Spacer()
                            if choice == current {
                                Image(systemName: "checkmark")
                                    .font(.body.bold())
                                    .foregroundStyle(.tint)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(choice.title)
                    .accessibilityAddTraits(choice == current ? [.isButton, .isSelected] : .isButton)
                }
            } footer: {
                Text("Changes the icon on your Home Screen.").footerStyle()
            }
        }
        .navigationTitle("App Icon")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func select(_ choice: AppIconChoice) async {
        guard choice != current else { return }
        guard UIApplication.shared.supportsAlternateIcons else {
            errorMessage = String(localized: "This iPhone can't change app icons.")
            return
        }
        do {
            try await UIApplication.shared.setAlternateIconName(choice.alternateIconName)
            current = choice
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Couldn't change the icon. Try again.")
        }
    }
}

/// An icon preview with the Home Screen's rounded corners.
struct AppIconPreview: View {
    let choice: AppIconChoice
    let size: CGFloat

    var body: some View {
        Image(choice.previewImageName)
            .resizable()
            .frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: size * 0.225, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                    .strokeBorder(.primary.opacity(0.12))
            }
            .accessibilityHidden(true)
    }
}

#Preview {
    @Previewable @State var icon = AppIconChoice.rainbow
    NavigationStack { AppIconPicker(current: $icon) }
}
