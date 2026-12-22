import Photos
import SwiftUI

/// Hiển thị thumbnail của PHAsset bất đồng bộ với bộ nhớ đệm.
struct AssetThumbnailView: View {
    let asset: PHAsset
    let targetSize: CGSize

    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?
    @State private var requestID: PHImageRequestID = PHInvalidImageRequestID

    var body: some View {
        ZStack {
            Rectangle()
                .fill(Color(.secondarySystemFill))

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .clipped()
        .task(id: asset.localIdentifier) {
            loadImage()
        }
        .onDisappear {
            if requestID != PHInvalidImageRequestID {
                PHImageManager.default().cancelImageRequest(requestID)
                requestID = PHInvalidImageRequestID
            }
        }
    }

    private func loadImage() {
        let pixelSize = CGSize(
            width: targetSize.width * displayScale,
            height: targetSize.height * displayScale
        )

        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true

        requestID = PHImageManager.default().requestImage(
            for: asset,
            targetSize: pixelSize,
            contentMode: .aspectFill,
            options: options
        ) { result, _ in
            if let result {
                Task { @MainActor in
                    self.image = result
                }
            }
        }
    }
}
