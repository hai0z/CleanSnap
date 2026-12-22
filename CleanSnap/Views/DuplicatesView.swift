import SwiftUI

struct DuplicatesView: View {
    @Bindable var viewModel: CleanerViewModel

    private var selectedDuplicates: [MediaItem] {
        viewModel.selectedDuplicateItems()
    }

    private var selectedBytes: Int64 {
        viewModel.bytesForItems(selectedDuplicates)
    }

    var body: some View {
        Group {
            if viewModel.duplicateGroups.isEmpty {
                ContentUnavailableView(
                    "Không có ảnh trùng lặp",
                    systemImage: "sparkles",
                    description: Text("Thư viện ảnh của bạn không còn ảnh trùng lặp hoặc chụp giống nhau.")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 16) {
                        ForEach(viewModel.duplicateGroups) { group in
                            DuplicateGroupCard(group: group, viewModel: viewModel)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 96)
                }
                .background(Color(.systemGroupedBackground))
            }
        }
        .navigationTitle("Ảnh trùng lặp")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !viewModel.duplicateGroups.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    if selectedDuplicates.isEmpty {
                        Button("Chọn bản sao") {
                            viewModel.selectAllRedundantDuplicates()
                        }
                    } else {
                        Button("Bỏ chọn") {
                            viewModel.clearSelection(for: viewModel.duplicateGroups.flatMap(\.items))
                        }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !selectedDuplicates.isEmpty {
                DeleteActionBar(
                    title: "Xóa \(selectedDuplicates.count) ảnh (\(ByteCountFormatter.vietnameseString(fromByteCount: selectedBytes)))",
                    isBusy: viewModel.isDeleting
                ) {
                    Task {
                        _ = await viewModel.deleteItems(selectedDuplicates)
                    }
                }
            }
        }
    }
}

private struct DuplicateGroupCard: View {
    let group: DuplicateGroup
    @Bindable var viewModel: CleanerViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(group.items.count) ảnh giống nhau")
                        .font(.subheadline.weight(.semibold))
                    Text(group.formattedDate)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text("Tiết kiệm \(ByteCountFormatter.vietnameseString(fromByteCount: group.reclaimableBytes))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.blue)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.blue.opacity(0.12), in: Capsule())
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(group.items) { item in
                        let isBest = item.id == group.bestItemID
                        let isSelected = viewModel.isSelected(item.id)

                        Button {
                            viewModel.toggleSelection(item.id)
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                AssetThumbnailView(
                                    asset: item.asset,
                                    targetSize: CGSize(width: 130, height: 155)
                                )
                                .frame(width: 130, height: 155)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(
                                            isSelected ? Color.red : (isBest ? Color.green : Color.clear),
                                            lineWidth: 2.5
                                        )
                                )

                                // Checkbox góc trên phải
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(isSelected ? .red : .white)
                                    .background(Circle().fill(isSelected ? Color.white : Color.black.opacity(0.35)))
                                    .padding(7)

                                // Nhãn "Tốt nhất" + dung lượng góc dưới
                                VStack {
                                    Spacer()
                                    HStack(spacing: 4) {
                                        if isBest {
                                            Label("Tốt nhất", systemImage: "crown.fill")
                                                .font(.caption2.weight(.bold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 3)
                                                .background(Color.green, in: Capsule())
                                        }
                                        Spacer(minLength: 0)
                                        Text(item.formattedSize)
                                            .font(.caption2.weight(.semibold))
                                            .foregroundStyle(.white)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 3)
                                            .background(Color.black.opacity(0.65), in: Capsule())
                                    }
                                    .padding(6)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

/// Thanh nút xóa cố định ở cạnh dưới màn hình.
struct DeleteActionBar: View {
    let title: String
    let isBusy: Bool
    let action: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            Button(role: .destructive, action: action) {
                HStack(spacing: 8) {
                    if isBusy {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "trash.fill")
                    }
                    Text(title)
                        .font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(.white)
                .background(Color.red, in: RoundedRectangle(cornerRadius: 14))
            }
            .disabled(isBusy)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(.ultraThinMaterial)
    }
}
