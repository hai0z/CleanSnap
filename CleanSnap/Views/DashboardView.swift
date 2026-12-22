import Photos
import SwiftUI

struct DashboardView: View {
    @Bindable var viewModel: CleanerViewModel
    @State private var showingSmartClean = false
    @State private var showingSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    storageHeroCard

                    if !viewModel.isAuthorized {
                        permissionCard
                    } else {
                        if viewModel.isScanning {
                            scanningProgressCard
                        } else {
                            smartCleanBanner
                            categoryListSection
                            safetyNoticeCard
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("CleanSnap")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                    .accessibilityLabel("Cài đặt quét")
                }

                if viewModel.isAuthorized {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            if viewModel.isScanning {
                                viewModel.cancelScan()
                            } else {
                                viewModel.startScan()
                            }
                        } label: {
                            Image(systemName: viewModel.isScanning ? "xmark.circle" : "arrow.clockwise")
                        }
                        .accessibilityLabel(viewModel.isScanning ? "Hủy quét" : "Quét lại")
                    }
                }
            }
            .sheet(isPresented: $showingSmartClean) {
                SmartCleanSheet(viewModel: viewModel)
            }
            .sheet(isPresented: $showingSettings) {
                ScanSettingsSheet(viewModel: viewModel)
            }
            .alert(
                "Thông báo",
                isPresented: Binding(
                    get: { viewModel.errorMessage != nil },
                    set: { if !$0 { viewModel.errorMessage = nil } }
                )
            ) {
                Button("Đóng", role: .cancel) {
                    viewModel.errorMessage = nil
                }
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
            .task {
                if viewModel.isAuthorized && !viewModel.hasCompletedInitialScan {
                    viewModel.startScan()
                }
            }
        }
    }

    // MARK: - Storage Ring Card

    private var storageHeroCard: some View {
        VStack(spacing: 16) {
            HStack(spacing: 20) {
                ZStack {
                    Circle()
                        .stroke(Color(.systemGray5), lineWidth: 14)

                    Circle()
                        .trim(from: 0, to: viewModel.storageOverview.usageRatio)
                        .stroke(
                            AngularGradient(
                                colors: [Color.blue, Color.cyan, Color.indigo, Color.blue],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 14, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 0.6), value: viewModel.storageOverview.usageRatio)

                    VStack(spacing: 2) {
                        Text("\(Int((viewModel.storageOverview.usageRatio * 100).rounded()))%")
                            .font(.title2.bold())
                            .monospacedDigit()
                        Text("Đã dùng")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 104, height: 104)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Bộ nhớ iPhone")
                        .font(.headline)

                    Text("\(viewModel.storageOverview.formattedUsed) / \(viewModel.storageOverview.formattedTotal)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()

                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 8, height: 8)
                        Text("Còn trống \(viewModel.storageOverview.formattedAvailable)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if viewModel.hasCompletedInitialScan {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                                .font(.caption)
                                .foregroundStyle(.orange)
                            Text("Có thể giải phóng \(viewModel.formattedTotalReclaimable)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.orange)
                        }
                    }
                }
                Spacer(minLength: 0)
            }

            if viewModel.totalSessionFreedBytes > 0 {
                HStack {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                    Text("Đã dọn được \(ByteCountFormatter.vietnameseString(fromByteCount: viewModel.totalSessionFreedBytes)) trong phiên này")
                        .font(.caption.weight(.medium))
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(18)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    // MARK: - Permission Card

    private var permissionCard: some View {
        VStack(spacing: 14) {
            Image(systemName: "photo.badge.checkmark")
                .font(.system(size: 42))
                .foregroundStyle(.blue)

            Text("Cho phép truy cập Thư viện Ảnh")
                .font(.headline)

            Text("CleanSnap phân tích ảnh trùng lặp, ảnh chụp màn hình và video lớn hoàn toàn trực tiếp trên iPhone. Không tải ảnh lên máy chủ.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if viewModel.authorizationStatus == .denied || viewModel.authorizationStatus == .restricted {
                Button {
                    viewModel.openAppSettings()
                } label: {
                    Text("Mở Cài đặt iPhone")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button {
                    Task {
                        await viewModel.requestPermissionAndScan()
                    }
                } label: {
                    Text("Cấp quyền & Quét ngay")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(22)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    // MARK: - Scanning Progress

    private var scanningProgressCard: some View {
        VStack(spacing: 14) {
            HStack {
                ProgressView()
                Text(viewModel.scanProgress.phaseTitle)
                    .font(.subheadline.weight(.medium))
                Spacer()
            }

            ProgressView(value: viewModel.scanProgress.fraction)
                .tint(.blue)

            HStack {
                Text("Đang xử lý cục bộ bằng Apple Vision")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Hủy", role: .destructive) {
                    viewModel.cancelScan()
                }
                .font(.caption.weight(.semibold))
            }
        }
        .padding(18)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
    }

    // MARK: - Smart Clean CTA

    private var smartCleanBanner: some View {
        Button {
            showingSmartClean = true
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color.white.opacity(0.22))
                        .frame(width: 48, height: 48)
                    Image(systemName: "wand.and.stars")
                        .font(.title2)
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Dọn dẹp thông minh")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(
                        viewModel.totalReclaimableBytes > 0
                            ? "Gợi ý xóa ảnh trùng & ảnh chụp màn hình cũ"
                            : "Thư viện ảnh của bạn đang rất gọn gàng!"
                    )
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.9))
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.9))
            }
            .padding(16)
            .background(
                LinearGradient(
                    colors: [Color.blue, Color.indigo],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 18)
            )
        }
        .buttonStyle(.plain)
        .disabled(viewModel.totalReclaimableBytes == 0)
    }

    // MARK: - Categories

    private var categoryListSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Danh mục dọn dẹp")
                .font(.headline)
                .padding(.horizontal, 4)

            NavigationLink {
                DuplicatesView(viewModel: viewModel)
            } label: {
                CategoryRowCard(
                    title: CleanupCategory.duplicates.title,
                    subtitle: "\(viewModel.duplicateGroups.count) nhóm • \(viewModel.duplicatesCount) bản sao thừa",
                    sizeText: ByteCountFormatter.vietnameseString(fromByteCount: viewModel.duplicatesReclaimableBytes),
                    systemImage: CleanupCategory.duplicates.systemImage,
                    tint: .blue
                )
            }
            .buttonStyle(.plain)

            NavigationLink {
                ScreenshotsView(viewModel: viewModel)
            } label: {
                CategoryRowCard(
                    title: CleanupCategory.screenshots.title,
                    subtitle: "\(viewModel.screenshots.count) ảnh (\(viewModel.oldScreenshots.count) ảnh > 30 ngày)",
                    sizeText: ByteCountFormatter.vietnameseString(fromByteCount: viewModel.screenshotsTotalBytes),
                    systemImage: CleanupCategory.screenshots.systemImage,
                    tint: .purple
                )
            }
            .buttonStyle(.plain)

            NavigationLink {
                LargeVideosView(viewModel: viewModel)
            } label: {
                CategoryRowCard(
                    title: CleanupCategory.largeVideos.title,
                    subtitle: "\(viewModel.largeVideos.count) video từ \(Int(viewModel.largeVideoMinMB)) MB trở lên",
                    sizeText: ByteCountFormatter.vietnameseString(fromByteCount: viewModel.largeVideosTotalBytes),
                    systemImage: CleanupCategory.largeVideos.systemImage,
                    tint: .orange
                )
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Safety Note

    private var safetyNoticeCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "shield.lefthalf.filled")
                .foregroundStyle(.green)
                .font(.title3)
            VStack(alignment: .leading, spacing: 4) {
                Text("An toàn & Riêng tư tuyệt đối")
                    .font(.subheadline.weight(.semibold))
                Text("Mọi ảnh và video khi xóa sẽ chuyển vào album \"Đã xóa gần đây\" trong ứng dụng Ảnh và có thể khôi phục trong 30 ngày. Để giải phóng dung lượng ngay lập tức, hãy dọn thêm mục đó trong Ảnh.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct CategoryRowCard: View {
    let title: String
    let subtitle: String
    let sizeText: String
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(tint.opacity(0.14))
                    .frame(width: 46, height: 46)
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(tint)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(sizeText)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(tint)
                    .monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct ScanSettingsSheet: View {
    @Bindable var viewModel: CleanerViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Ngưỡng video dung lượng lớn") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Dung lượng tối thiểu")
                            Spacer()
                            Text("\(Int(viewModel.largeVideoMinMB)) MB")
                                .fontWeight(.semibold)
                                .monospacedDigit()
                        }
                        Slider(value: $viewModel.largeVideoMinMB, in: 10...500, step: 10)
                    }
                }

                Section("Độ nhạy nhận diện ảnh gần giống") {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Ngưỡng sai khác Vision")
                            Spacer()
                            Text(String(format: "%.2f", viewModel.similarityThreshold))
                                .fontWeight(.semibold)
                                .monospacedDigit()
                        }
                        Slider(value: $viewModel.similarityThreshold, in: 0.15...0.75, step: 0.05)
                        Text("Giá trị nhỏ (0.15–0.30) chỉ gom ảnh gần như giống hệt. Giá trị cao hơn gom cả các góc chụp liên tiếp.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button("Áp dụng & Quét lại thư viện") {
                        dismiss()
                        viewModel.startScan()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Cài đặt quét")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Xong") { dismiss() }
                }
            }
        }
    }
}
