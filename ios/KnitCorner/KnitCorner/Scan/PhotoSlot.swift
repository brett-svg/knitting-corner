import PhotosUI
import SwiftUI

/// One label photo: empty with Take Photo / Choose Photo, or the photo with a remove button.
struct PhotoSlot: View {
    let title: LocalizedStringKey
    let hint: LocalizedStringKey
    @Binding var photo: LabelPhoto?

    @State private var isShowingCamera = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var loadFailed = false
    @State private var isPreparing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            if let photo {
                Image(uiImage: photo.image)
                    .resizable()
                    .scaledToFill()
                    .accessibilityLabel(Text("\(Text(title)), photo"))
                    .frame(maxWidth: .infinity)
                    .frame(height: 220)
                    .clipShape(.rect(cornerRadius: 16))
                    .overlay(alignment: .topTrailing) {
                        Button("Remove Photo", systemImage: "xmark") { self.photo = nil }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.glass)
                            .buttonBorderShape(.circle)
                            .padding(8)
                    }
            } else if isPreparing {
                ProgressView("Preparing photo…")
                    .frame(maxWidth: .infinity, minHeight: 160)
            } else {
                VStack(spacing: 12) {
                    Text(hint)
                        .font(.subheadline)
                        .foregroundStyle(Color.primary.opacity(0.75))
                        .multilineTextAlignment(.center)
                    HStack(spacing: 12) {
                        if CameraPicker.isAvailable {
                            Button("Take Photo", systemImage: "camera") { isShowingCamera = true }
                                .buttonStyle(.borderedProminent)
                        }
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Label("Choose Photo", systemImage: "photo.on.rectangle")
                        }
                        .buttonStyle(.bordered)
                        // Neutral secondary action: dark text keeps it well above 4.5:1 contrast,
                        // and leaves violet for the primary action.
                        .tint(.primary)
                    }
                    if loadFailed {
                        ErrorRow(message: String(localized: "Couldn't open that photo. Try another."))
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 160)
                .padding()
                .overlay {
                    // A dashed outline reads as "photo goes here", and keeps the buttons on a plain
                    // background, where their text has full contrast.
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(Color.primary.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                        .accessibilityHidden(true)
                }
            }
        }
        .fullScreenCover(isPresented: $isShowingCamera) {
            CameraPicker { image in prepare { image } }
                .ignoresSafeArea()
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            pickerItem = nil
            prepare {
                let data = try? await item.loadTransferable(type: Data.self)
                return data.flatMap(UIImage.init(data:))
            }
        }
    }

    /// Loads an image, then turns it so the label's text is upright (see `LabelPhoto.prepared`).
    private func prepare(_ load: @escaping () async -> UIImage?) {
        isPreparing = true
        loadFailed = false
        Task {
            let loaded: LabelPhoto? = if let image = await load() { await LabelPhoto.prepared(image) } else { nil }
            loadFailed = loaded == nil
            if let loaded { photo = loaded }
            isPreparing = false
        }
    }
}
