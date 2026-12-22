import Foundation
import Photos
import UIKit
import Vision

/// Kết quả quét toàn bộ thư viện ảnh và video.
struct PhotoScanOutput {
    let duplicateGroups: [DuplicateGroup]
    let screenshots: [MediaItem]
    let largeVideos: [MediaItem]
    let totalPhotosScanned: Int
}

/// Dịch vụ quét ảnh trùng lặp (Vision), ảnh chụp màn hình và video lớn bằng PhotoKit.
final class PhotoScannerService {
    private let imageManager = PHCachingImageManager()

    func currentAuthorizationStatus() -> PHAuthorizationStatus {
        PHPhotoLibrary.authorizationStatus(for: .readWrite)
    }

    func requestAuthorization() async -> PHAuthorizationStatus {
        await PHPhotoLibrary.requestAuthorization(for: .readWrite)
    }

    /// Quét thư viện ảnh với báo cáo tiến trình theo thời gian thực.
    func scanLibrary(
        largeVideoMinBytes: Int64,
        similarityThreshold: Float,
        maxPhotosForDuplicateScan: Int = 1200,
        onProgress: @escaping @Sendable (ScanProgress) -> Void
    ) async throws -> PhotoScanOutput {
        // 1. Quét ảnh chụp màn hình
        onProgress(ScanProgress(phaseTitle: "Đang quét ảnh chụp màn hình...", processed: 0, total: 1))
        let screenshots = try fetchScreenshots()
        try Task.checkCancellation()

        // 2. Quét video dung lượng lớn
        onProgress(ScanProgress(phaseTitle: "Đang phân tích video dung lượng lớn...", processed: 0, total: 1))
        let largeVideos = try fetchLargeVideos(minBytes: largeVideoMinBytes)
        try Task.checkCancellation()

        // 3. Quét ảnh trùng lặp và ảnh gần giống bằng Vision FeaturePrint
        let (duplicateGroups, totalScanned) = try await detectDuplicatePhotos(
            similarityThreshold: similarityThreshold,
            maxCount: maxPhotosForDuplicateScan,
            onProgress: onProgress
        )

        return PhotoScanOutput(
            duplicateGroups: duplicateGroups,
            screenshots: screenshots,
            largeVideos: largeVideos,
            totalPhotosScanned: totalScanned
        )
    }

    /// Xóa an toàn các asset đã chọn (chuyển vào mục "Đã xóa gần đây" của iOS trong 30 ngày).
    func deleteAssets(_ assets: [PHAsset]) async throws {
        guard !assets.isEmpty else { return }
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(assets as NSArray)
        }
    }

    // MARK: - Private Fetch Helpers

    private func fetchScreenshots() throws -> [MediaItem] {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(
            format: "(mediaSubtype & %d) != 0",
            PHAssetMediaSubtype.photoScreenshot.rawValue
        )
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]

        let result = PHAsset.fetchAssets(with: .image, options: options)
        var items: [MediaItem] = []
        items.reserveCapacity(result.count)

        result.enumerateObjects { asset, _, stop in
            if Task.isCancelled {
                stop.pointee = true
                return
            }
            items.append(self.makeMediaItem(from: asset))
        }
        try Task.checkCancellation()
        return items
    }

    private func fetchLargeVideos(minBytes: Int64) throws -> [MediaItem] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]

        let result = PHAsset.fetchAssets(with: .video, options: options)
        var items: [MediaItem] = []

        result.enumerateObjects { asset, _, stop in
            if Task.isCancelled {
                stop.pointee = true
                return
            }
            let item = self.makeMediaItem(from: asset)
            if item.fileSize >= minBytes {
                items.append(item)
            }
        }
        try Task.checkCancellation()
        return items.sorted { $0.fileSize > $1.fileSize }
    }

    private func detectDuplicatePhotos(
        similarityThreshold: Float,
        maxCount: Int,
        onProgress: @escaping @Sendable (ScanProgress) -> Void
    ) async throws -> ([DuplicateGroup], Int) {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(
            format: "(mediaSubtype & %d) == 0",
            PHAssetMediaSubtype.photoScreenshot.rawValue
        )
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = maxCount

        let fetchResult = PHAsset.fetchAssets(with: .image, options: options)
        let total = fetchResult.count
        guard total > 1 else { return ([], total) }

        var candidates: [MediaItem] = []
        candidates.reserveCapacity(total)
        fetchResult.enumerateObjects { asset, _, _ in
            candidates.append(self.makeMediaItem(from: asset))
        }

        // Trích xuất đặc trưng ảnh (VNFeaturePrintObservation) trên thumbnail nhỏ để tối ưu RAM & pin
        var prints: [(item: MediaItem, observation: VNFeaturePrintObservation)] = []
        prints.reserveCapacity(total)

        for (index, item) in candidates.enumerated() {
            try Task.checkCancellation()

            if index % 10 == 0 || index == total - 1 {
                onProgress(
                    ScanProgress(
                        phaseTitle: "Đang phân tích ảnh trùng lặp (\(index + 1)/\(total))...",
                        processed: index + 1,
                        total: total
                    )
                )
            }

            guard let cgImage = await requestAnalysisCGImage(for: item.asset) else { continue }
            if let observation = generateFeaturePrint(from: cgImage) {
                prints.append((item, observation))
            }
        }

        // Gom nhóm ảnh tương tự: ưu tiên so sánh cửa sổ gần thời gian chụp để tránh O(n^2) quá nặng
        onProgress(ScanProgress(phaseTitle: "Đang gom nhóm ảnh trùng lặp...", processed: total, total: total))
        let groups = clusterSimilarPhotos(prints: prints, threshold: similarityThreshold)
        return (groups, total)
    }

    private func clusterSimilarPhotos(
        prints: [(item: MediaItem, observation: VNFeaturePrintObservation)],
        threshold: Float
    ) -> [DuplicateGroup] {
        var visited = Array(repeating: false, count: prints.count)
        var groups: [DuplicateGroup] = []
        let lookaheadWindow = 60

        for i in 0..<prints.count {
            if visited[i] { continue }

            var cluster: [MediaItem] = [prints[i].item]
            var distances: [Float] = []
            let upperBound = min(prints.count, i + lookaheadWindow)

            for j in (i + 1)..<upperBound {
                if visited[j] { continue }

                var distance: Float = .greatestFiniteMagnitude
                do {
                    try prints[i].observation.computeDistance(&distance, to: prints[j].observation)
                } catch {
                    continue
                }

                if distance <= threshold {
                    visited[j] = true
                    cluster.append(prints[j].item)
                    distances.append(distance)
                }
            }

            if cluster.count >= 2 {
                visited[i] = true
                let sortedCluster = cluster.sorted { $0.qualityScore > $1.qualityScore }
                let bestID = sortedCluster.first?.id ?? cluster[0].id
                let avgDistance = distances.isEmpty ? 0 : distances.reduce(0, +) / Float(distances.count)

                groups.append(
                    DuplicateGroup(
                        id: "dup-\(bestID)",
                        items: sortedCluster,
                        bestItemID: bestID,
                        averageDistance: avgDistance
                    )
                )
            }
        }

        return groups.sorted { $0.reclaimableBytes > $1.reclaimableBytes }
    }

    private func requestAnalysisCGImage(for asset: PHAsset) async -> CGImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions()
            options.deliveryMode = .fastFormat
            options.resizeMode = .fast
            options.isNetworkAccessAllowed = false
            options.isSynchronous = false

            var resumed = false
            imageManager.requestImage(
                for: asset,
                targetSize: CGSize(width: 224, height: 224),
                contentMode: .aspectFill,
                options: options
            ) { image, _ in
                guard !resumed else { return }
                resumed = true
                continuation.resume(returning: image?.cgImage)
            }
        }
    }

    private func generateFeaturePrint(from cgImage: CGImage) -> VNFeaturePrintObservation? {
        let request = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
            return request.results?.first as? VNFeaturePrintObservation
        } catch {
            return nil
        }
    }

    private func makeMediaItem(from asset: PHAsset) -> MediaItem {
        MediaItem(
            id: asset.localIdentifier,
            asset: asset,
            fileSize: estimateFileSize(for: asset),
            creationDate: asset.creationDate,
            pixelWidth: asset.pixelWidth,
            pixelHeight: asset.pixelHeight,
            duration: asset.duration,
            isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot),
            isVideo: asset.mediaType == .video
        )
    }

    private func estimateFileSize(for asset: PHAsset) -> Int64 {
        let resources = PHAssetResource.assetResources(for: asset)
        let exactTotal = resources.reduce(Int64(0)) { partial, resource in
            if let size = resource.value(forKey: "fileSize") as? Int64 {
                return partial + size
            }
            if let sizeNumber = resource.value(forKey: "fileSize") as? NSNumber {
                return partial + sizeNumber.int64Value
            }
            return partial
        }

        if exactTotal > 0 {
            return exactTotal
        }

        // Dự phòng ước lượng khi asset nằm trên iCloud chưa có metadata kích thước
        if asset.mediaType == .video {
            return Int64(max(1.0, asset.duration) * 1_800_000)
        }
        return Int64(max(150_000, (asset.pixelWidth * asset.pixelHeight) / 4))
    }
}
