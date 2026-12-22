import Foundation
import Observation
import Photos
import UIKit

@MainActor
@Observable
final class CleanerViewModel {
    // MARK: - Services
    private let storageService = StorageInfoService()
    private let scannerService = PhotoScannerService()
    private var scanTask: Task<Void, Never>?

    // MARK: - State
    var authorizationStatus: PHAuthorizationStatus = .notDetermined
    var storageOverview: StorageOverview = StorageOverview(totalBytes: 0, availableBytes: 0)

    var duplicateGroups: [DuplicateGroup] = []
    var screenshots: [MediaItem] = []
    var largeVideos: [MediaItem] = []

    var selectedAssetIDs: Set<String> = []
    var isScanning = false
    var isDeleting = false
    var hasCompletedInitialScan = false
    var scanProgress: ScanProgress = .idle
    var totalPhotosScanned = 0
    var errorMessage: String?
    var lastCleanupResult: CleanupResult?
    var totalSessionFreedBytes: Int64 = 0

    // MARK: - Settings
    var largeVideoMinMB: Double = 20 {
        didSet {
            if largeVideoMinMB < 5 { largeVideoMinMB = 5 }
        }
    }
    var similarityThreshold: Double = 0.45
    var screenshotOlderThan30DaysOnly = false

    init() {
        refreshStorage()
        authorizationStatus = scannerService.currentAuthorizationStatus()
    }

    // MARK: - Computed Metrics

    var isAuthorized: Bool {
        authorizationStatus == .authorized || authorizationStatus == .limited
    }

    var duplicatesCount: Int {
        duplicateGroups.reduce(0) { $0 + $1.redundantItems.count }
    }

    var duplicatesReclaimableBytes: Int64 {
        duplicateGroups.reduce(0) { $0 + $1.reclaimableBytes }
    }

    var screenshotsTotalBytes: Int64 {
        screenshots.reduce(0) { $0 + $1.fileSize }
    }

    var oldScreenshots: [MediaItem] {
        screenshots.filter(\.isOlderThan30Days)
    }

    var filteredScreenshots: [MediaItem] {
        screenshotOlderThan30DaysOnly ? oldScreenshots : screenshots
    }

    var largeVideosTotalBytes: Int64 {
        largeVideos.reduce(0) { $0 + $1.fileSize }
    }

    var totalReclaimableBytes: Int64 {
        duplicatesReclaimableBytes + screenshotsTotalBytes + largeVideosTotalBytes
    }

    var formattedTotalReclaimable: String {
        ByteCountFormatter.vietnameseString(fromByteCount: totalReclaimableBytes)
    }

    var smartCleanRecommendedDuplicateIDs: Set<String> {
        Set(duplicateGroups.flatMap { $0.redundantItems.map(\.id) })
    }

    var smartCleanRecommendedOldScreenshotIDs: Set<String> {
        Set(oldScreenshots.map(\.id))
    }

    // MARK: - Actions

    func refreshStorage() {
        storageOverview = storageService.fetchStorageOverview()
    }

    func requestPermissionAndScan() async {
        let status = await scannerService.requestAuthorization()
        authorizationStatus = status
        if isAuthorized {
            startScan()
        }
    }

    func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    func startScan() {
        guard isAuthorized else { return }
        scanTask?.cancel()
        errorMessage = nil
        isScanning = true
        scanProgress = ScanProgress(phaseTitle: "Đang chuẩn bị quét thư viện...", processed: 0, total: 1)

        let minBytes = Int64(largeVideoMinMB * 1_048_576)
        let threshold = Float(similarityThreshold)
        let scanner = scannerService

        scanTask = Task {
            do {
                let output = try await Task.detached(priority: .userInitiated) {
                    try await scanner.scanLibrary(
                        largeVideoMinBytes: minBytes,
                        similarityThreshold: threshold
                    ) { progress in
                        Task { @MainActor in
                            self.scanProgress = progress
                        }
                    }
                }.value

                guard !Task.isCancelled else { return }

                self.duplicateGroups = output.duplicateGroups
                self.screenshots = output.screenshots
                self.largeVideos = output.largeVideos
                self.totalPhotosScanned = output.totalPhotosScanned
                self.hasCompletedInitialScan = true
                self.isScanning = false
                self.scanProgress = .idle
                self.refreshStorage()

                // Tự động chọn sẵn các bản sao trùng lặp (giữ ảnh tốt nhất) để người dùng xem nhanh
                self.selectedAssetIDs = self.smartCleanRecommendedDuplicateIDs
            } catch is CancellationError {
                self.isScanning = false
                self.scanProgress = .idle
            } catch {
                self.isScanning = false
                self.scanProgress = .idle
                self.errorMessage = "Không thể quét thư viện ảnh: \(error.localizedDescription)"
            }
        }
    }

    func cancelScan() {
        scanTask?.cancel()
        isScanning = false
        scanProgress = .idle
    }

    func toggleSelection(_ itemID: String) {
        if selectedAssetIDs.contains(itemID) {
            selectedAssetIDs.remove(itemID)
        } else {
            selectedAssetIDs.insert(itemID)
        }
    }

    func isSelected(_ itemID: String) -> Bool {
        selectedAssetIDs.contains(itemID)
    }

    func selectAllRedundantDuplicates() {
        for group in duplicateGroups {
            selectedAssetIDs.remove(group.bestItemID)
            for item in group.redundantItems {
                selectedAssetIDs.insert(item.id)
            }
        }
    }

    func clearSelection(for items: [MediaItem]) {
        for item in items {
            selectedAssetIDs.remove(item.id)
        }
    }

    func selectAll(_ items: [MediaItem]) {
        for item in items {
            selectedAssetIDs.insert(item.id)
        }
    }

    func selectedItems(in items: [MediaItem]) -> [MediaItem] {
        items.filter { selectedAssetIDs.contains($0.id) }
    }

    func selectedDuplicateItems() -> [MediaItem] {
        duplicateGroups
            .flatMap(\.items)
            .filter { selectedAssetIDs.contains($0.id) }
    }

    func bytesForItems(_ items: [MediaItem]) -> Int64 {
        items.reduce(0) { $0 + $1.fileSize }
    }

    func deleteItems(_ items: [MediaItem]) async -> Bool {
        guard !items.isEmpty else { return false }

        // Tránh xóa trùng cùng 1 PHAsset nếu xuất hiện ở nhiều danh mục
        var uniqueByID: [String: MediaItem] = [:]
        for item in items {
            uniqueByID[item.id] = item
        }
        let uniqueItems = Array(uniqueByID.values)
        let bytesToFree = uniqueItems.reduce(Int64(0)) { $0 + $1.fileSize }

        isDeleting = true
        errorMessage = nil

        do {
            try await scannerService.deleteAssets(uniqueItems.map(\.asset))
            let deletedIDs = Set(uniqueItems.map(\.id))

            // Cập nhật lại dữ liệu hiển thị ngay lập tức
            screenshots.removeAll { deletedIDs.contains($0.id) }
            largeVideos.removeAll { deletedIDs.contains($0.id) }
            duplicateGroups = duplicateGroups.compactMap { group in
                let remaining = group.items.filter { !deletedIDs.contains($0.id) }
                guard remaining.count >= 2 else { return nil }
                let bestID = remaining.contains(where: { $0.id == group.bestItemID })
                    ? group.bestItemID
                    : (remaining.max(by: { $0.qualityScore < $1.qualityScore })?.id ?? remaining[0].id)
                return DuplicateGroup(
                    id: group.id,
                    items: remaining,
                    bestItemID: bestID,
                    averageDistance: group.averageDistance
                )
            }

            selectedAssetIDs.subtract(deletedIDs)
            totalSessionFreedBytes += bytesToFree
            lastCleanupResult = CleanupResult(
                deletedCount: uniqueItems.count,
                freedBytes: bytesToFree,
                completedAt: Date()
            )
            refreshStorage()
            isDeleting = false
            return true
        } catch {
            isDeleting = false
            // Người dùng hủy hộp thoại xác nhận xóa của iOS không phải lỗi nghiêm trọng
            if (error as? PHPhotosError)?.code != .userCancelled {
                errorMessage = "Không thể xóa mục đã chọn: \(error.localizedDescription)"
            }
            return false
        }
    }
}
