import PhotosUI
import SwiftUI

/// A form section showing a photo with "Take Photo" and "Choose from Library". The picked photo
/// is resized like label photos (1280 px, JPEG) and handed to `upload`, which saves it right away.
struct PhotoChangeSection: View {
    let path: String?
    let swatchHexes: [String]
    let upload: (Data) async throws -> Void

    @Environment(AuthModel.self) private var auth
    @State private var isShowingCamera = false
    @State private var isShowingLibrary = false
    @State private var libraryItem: PhotosPickerItem?
    @State private var preview: UIImage?
    @State private var isUploading = false
    @State private var errorMessage: String?

    var body: some View {
        Section {
            HStack(spacing: 14) {
                Group {
                    if let preview {
                        Image(uiImage: preview).resizable().scaledToFill()
                    } else {
                        YarnPhoto(path: path, swatchHexes: swatchHexes)
                    }
                }
                .frame(width: 72, height: 72)
                .clipShape(.rect(cornerRadius: 12))
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 8) {
                    if isUploading {
                        HStack(spacing: 6) { ProgressView(); Text("Saving photo…") }
                    } else {
                        if CameraPicker.isAvailable {
                            Button("Take Photo", systemImage: "camera") { isShowingCamera = true }
                        }
                        Button("Choose from Library", systemImage: "photo.on.rectangle") { isShowingLibrary = true }
                    }
                }
            }
            if let errorMessage { ErrorRow(message: errorMessage) }
        } header: {
            SectionHeader("Photo")
        }
        .fullScreenCover(isPresented: $isShowingCamera) {
            CameraPicker { image in Task { await use(image) } }
                .ignoresSafeArea()
        }
        .photosPicker(isPresented: $isShowingLibrary, selection: $libraryItem, matching: .images)
        .onChange(of: libraryItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    await use(image)
                } else {
                    errorMessage = String(localized: "That photo couldn't be opened.")
                }
                libraryItem = nil
            }
        }
    }

    private func use(_ image: UIImage) async {
        guard let photo = LabelPhoto(image) else {
            errorMessage = String(localized: "That photo couldn't be used.")
            return
        }
        preview = photo.image
        isUploading = true
        defer { isUploading = false }
        do {
            try await upload(photo.jpeg)
            errorMessage = nil
        } catch {
            preview = nil
            errorMessage = error.localizedDescription
            auth.handle(error)
        }
    }
}
