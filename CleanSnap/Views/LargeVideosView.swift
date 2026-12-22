import AVKit
import Photos
import SwiftUI

struct LargeVideosView: View {
    @Bindable var viewModel: CleanerViewModel
    @State private var previewVideo: MediaItem?

    private var selectedVideos: [MediaItem] {
        viewModel.selectedItems(in: viewModel.largeVideos)
    }

    private var selectedBytes: Int64 {
        viewModel.bytesForItems(selectedVideos)
    }

    var body: some View {
        Group {
            if viewModel.largeVideos.isEmpty {
                ContentUnavailableView(
                    "Không có video lớn",
                    systemImage: "film.stack",
                    description: Text("Không tìm thấy video nào lớn hơn \(Int(viewModel.largeVideoMinMB)) MB.")
                )
            } else {
                List {
                    ForEach(viewModel.largeVideos) { item in
                        let isSelected = viewModel.isSelected(item.id)
                        HStack(spacing: 12) {
                            Button {
                                viewModel.toggleSelection(item.id)
                            } label: {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(isSelected ? .red : .secondary)
                            }
                            .buttonStyle(.plain)

                            Button {
                                previewVideo = item
                            } label: {
                                ZStack(alignment: .bottomTrailing) {
                                    AssetThumbnailView(
                                        asset: item.asset,
                                        targetSize: CGSize(width: 92, height: 68)
                                    )
                                    .frame(width: 92, height: 68)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))

                                    Image(systemName: "play.fill")
                                        .font(.caption)
                                        .foregroundStyle(.white)
                                        .padding(6)
                                        .background(Color.black.opacity(0.55), in: Circle())
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                                    Text(item.formattedDuration)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 4))
                                        .padding(4)
                                }
                            }
                            .buttonStyle(.plain)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.formattedSize)
                                    .font(.headline)
                                    .foregroundStyle(.orange)
                                    .monospacedDigit()

                                HStack(spacing: 6) {
                                    Text(item.resolutionLabel)
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color(.tertiarySystemFill), in: Capsule())

                                    if let date = item.creationDate {
                                        Text(date, style: .date)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }

                            Spacer()
                        }
                        .padding(.vertical, 4)
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle("Video dung lượng lớn")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !viewModel.largeVideos.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    if selectedVideos.count == viewModel.largeVideos.count {
                        Button("Bỏ chọn") {
                            viewModel.clearSelection(for: viewModel.largeVideos)
                        }
                    } else {
                        Button("Chọn tất cả") {
                            viewModel.selectAll(viewModel.largeVideos)
                        }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !selectedVideos.isEmpty {
                DeleteActionBar(
                    title: "Xóa \(selectedVideos.count) video (\(ByteCountFormatter.vietnameseString(fromByteCount: selectedBytes)))",
                    isBusy: viewModel.isDeleting
                ) {
                    Task {
                        _ = await viewModel.deleteItems(selectedVideos)
                    }
                }
            }
        }
        .sheet(item: $previewVideo) { video in
            VideoPreviewSheet(item: video)
        }
    }
}

private struct VideoPreviewSheet: View {
    let item: MediaItem
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if let player {
                    VideoPlayer(player: player)
                        .ignoresSafeArea(edges: .bottom)
                } else if isLoading {
                    ProgressView("Đang tải video...")
                        .tint(.white)
                        .foregroundStyle(.white)
                } else {
                    Text("Không thể phát video này (có thể đang lưu trên iCloud).")
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding()
                }
            }
            .navigationTitle("\(item.formattedSize) • \(item.resolutionLabel)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Đóng") { dismiss() }
                }
            }
            .task {
                await loadPlayerItem()
            }
            .onDisappear {
                player?.pause()
            }
        }
    }

    private func loadPlayerItem() async {
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .automatic

        let avAsset: AVAsset? = await withCheckedContinuation { continuation in
            PHImageManager.default().requestAVAsset(forVideo: item.asset, options: options) { asset, _, _ in
                continuation.resume(returning: asset)
            }
        }

        isLoading = false
        if let avAsset {
            let newPlayer = AVPlayer(playerItem: AVPlayerItem(asset: avAsset))
            player = newPlayer
            newPlayer.play()
        }
    }
}
