import SwiftUI

struct SmartCleanSheet: View {
    @Bindable var viewModel: CleanerViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var includeDuplicates = true
    @State private var includeOldScreenshots = true
    @State private var includeLargeVideos = false
    @State private var completedResult: CleanupResult?

    private var itemsToDelete: [MediaItem] {
        var result: [MediaItem] = []
        if includeDuplicates {
            result.append(contentsOf: viewModel.duplicateGroups.flatMap(\.redundantItems))
        }
        if includeOldScreenshots {
            result.append(contentsOf: viewModel.oldScreenshots)
        }
        if includeLargeVideos {
            result.append(contentsOf: viewModel.largeVideos)
        }
        return result
    }

    private var totalBytesToFree: Int64 {
        var seen = Set<String>()
        return itemsToDelete.reduce(Int64(0)) { partial, item in
            if seen.insert(item.id).inserted {
                return partial + item.fileSize
            }
            return partial
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let result = completedResult {
                    completionView(result: result)
                } else {
                    selectionView
                }
            }
            .navigationTitle("Dọn dẹp thông minh")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }

    private var selectionView: some View {
        VStack(spacing: 0) {
            List {
                Section {
                    VStack(spacing: 6) {
                        Text("Dung lượng dự kiến giải phóng")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(ByteCountFormatter.vietnameseString(fromByteCount: totalBytesToFree))
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .foregroundStyle(.blue)
                            .monospacedDigit()
                        Text("\(itemsToDelete.count) mục sẽ được chuyển vào \"Đã xóa gần đây\"")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                }

                Section("Chọn hạng mục muốn dọn") {
                    Toggle(isOn: $includeDuplicates) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Bản sao ảnh trùng lặp (\(viewModel.duplicatesCount))")
                                .font(.subheadline.weight(.medium))
                            Text("Luôn giữ lại ảnh nét nhất • \(ByteCountFormatter.vietnameseString(fromByteCount: viewModel.duplicatesReclaimableBytes))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disabled(viewModel.duplicatesCount == 0)

                    Toggle(isOn: $includeOldScreenshots) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Ảnh chụp màn hình cũ > 30 ngày (\(viewModel.oldScreenshots.count))")
                                .font(.subheadline.weight(.medium))
                            Text(ByteCountFormatter.vietnameseString(fromByteCount: viewModel.bytesForItems(viewModel.oldScreenshots)))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disabled(viewModel.oldScreenshots.isEmpty)

                    Toggle(isOn: $includeLargeVideos) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Video dung lượng lớn (\(viewModel.largeVideos.count))")
                                .font(.subheadline.weight(.medium))
                            Text("Tắt mặc định để tránh xóa nhầm • \(ByteCountFormatter.vietnameseString(fromByteCount: viewModel.largeVideosTotalBytes))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disabled(viewModel.largeVideos.isEmpty)
                }
            }

            VStack(spacing: 8) {
                Button(role: .destructive) {
                    Task {
                        let success = await viewModel.deleteItems(itemsToDelete)
                        if success {
                            completedResult = viewModel.lastCleanupResult
                        }
                    }
                } label: {
                    HStack {
                        if viewModel.isDeleting {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: "wand.and.stars")
                        }
                        Text("Dọn ngay \(ByteCountFormatter.vietnameseString(fromByteCount: totalBytesToFree))")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(.white)
                    .background(
                        itemsToDelete.isEmpty ? Color.gray : Color.blue,
                        in: RoundedRectangle(cornerRadius: 14)
                    )
                }
                .disabled(itemsToDelete.isEmpty || viewModel.isDeleting)
            }
            .padding(16)
            .background(.ultraThinMaterial)
        }
    }

    private func completionView(result: CleanupResult) -> some View {
        VStack(spacing: 18) {
            Spacer()

            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 68))
                .foregroundStyle(.green)

            Text("Dọn dẹp hoàn tất!")
                .font(.title2.bold())

            Text("Đã xóa \(result.deletedCount) mục và giải phóng khoảng \(result.formattedFreedBytes).")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            VStack(alignment: .leading, spacing: 6) {
                Label("Mẹo giải phóng bộ nhớ tức thì", systemImage: "lightbulb.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
                Text("Mở ứng dụng Ảnh → Album → Đã xóa gần đây → Chọn → Xóa tất cả để bộ nhớ trống tăng lên ngay lập tức.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal, 20)

            Spacer()

            Button("Quay lại màn hình chính") {
                dismiss()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.bottom, 24)
        }
    }
}
