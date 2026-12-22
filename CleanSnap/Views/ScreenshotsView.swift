import SwiftUI

struct ScreenshotsView: View {
    @Bindable var viewModel: CleanerViewModel

    private let columns = [
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6),
        GridItem(.flexible(), spacing: 6)
    ]

    private var visibleScreenshots: [MediaItem] {
        viewModel.filteredScreenshots
    }

    private var selectedScreenshots: [MediaItem] {
        viewModel.selectedItems(in: visibleScreenshots)
    }

    private var selectedBytes: Int64 {
        viewModel.bytesForItems(selectedScreenshots)
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Bộ lọc", selection: $viewModel.screenshotOlderThan30DaysOnly) {
                Text("Tất cả (\(viewModel.screenshots.count))").tag(false)
                Text("Cũ hơn 30 ngày (\(viewModel.oldScreenshots.count))").tag(true)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            if visibleScreenshots.isEmpty {
                ContentUnavailableView(
                    "Không có ảnh chụp màn hình",
                    systemImage: "camera.viewfinder",
                    description: Text(
                        viewModel.screenshotOlderThan30DaysOnly
                            ? "Không có ảnh chụp màn hình nào cũ hơn 30 ngày."
                            : "Thư viện của bạn không có ảnh chụp màn hình."
                    )
                )
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(visibleScreenshots) { item in
                            let isSelected = viewModel.isSelected(item.id)
                            Button {
                                viewModel.toggleSelection(item.id)
                            } label: {
                                ZStack(alignment: .topTrailing) {
                                    AssetThumbnailView(
                                        asset: item.asset,
                                        targetSize: CGSize(width: 140, height: 210)
                                    )
                                    .aspectRatio(0.68, contentMode: .fill)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .stroke(isSelected ? Color.red : Color.clear, lineWidth: 2.5)
                                    )

                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(isSelected ? .red : .white)
                                        .background(Circle().fill(isSelected ? Color.white : Color.black.opacity(0.35)))
                                        .padding(6)

                                    VStack {
                                        Spacer()
                                        HStack {
                                            Text(item.formattedSize)
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.black.opacity(0.65), in: Capsule())
                                            Spacer()
                                        }
                                        .padding(5)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 96)
                }
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Ảnh chụp màn hình")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !visibleScreenshots.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    if selectedScreenshots.count == visibleScreenshots.count {
                        Button("Bỏ chọn") {
                            viewModel.clearSelection(for: visibleScreenshots)
                        }
                    } else {
                        Button("Chọn tất cả") {
                            viewModel.selectAll(visibleScreenshots)
                        }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !selectedScreenshots.isEmpty {
                DeleteActionBar(
                    title: "Xóa \(selectedScreenshots.count) ảnh (\(ByteCountFormatter.vietnameseString(fromByteCount: selectedBytes)))",
                    isBusy: viewModel.isDeleting
                ) {
                    Task {
                        _ = await viewModel.deleteItems(selectedScreenshots)
                    }
                }
            }
        }
    }
}
