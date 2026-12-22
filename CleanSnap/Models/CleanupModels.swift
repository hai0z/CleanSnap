import Foundation
import Photos

/// Thông tin tổng quan bộ nhớ thực tế của thiết bị iPhone.
struct StorageOverview: Sendable {
    let totalBytes: Int64
    let availableBytes: Int64

    var usedBytes: Int64 {
        max(0, totalBytes - availableBytes)
    }

    var usageRatio: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(usedBytes) / Double(totalBytes)))
    }

    var formattedUsed: String {
        ByteCountFormatter.vietnameseString(fromByteCount: usedBytes)
    }

    var formattedTotal: String {
        ByteCountFormatter.vietnameseString(fromByteCount: totalBytes)
    }

    var formattedAvailable: String {
        ByteCountFormatter.vietnameseString(fromByteCount: availableBytes)
    }
}

/// Đại diện cho một ảnh hoặc video trong thư viện Photos.
struct MediaItem: Identifiable, Hashable {
    let id: String
    let asset: PHAsset
    let fileSize: Int64
    let creationDate: Date?
    let pixelWidth: Int
    let pixelHeight: Int
    let duration: TimeInterval
    let isScreenshot: Bool
    let isVideo: Bool

    /// Điểm chất lượng dùng để tự động đề xuất ảnh giữ lại ("Tốt nhất") trong nhóm trùng lặp.
    var qualityScore: Double {
        let megapixels = Double(pixelWidth * pixelHeight) / 1_000_000.0
        let sizeMB = Double(fileSize) / 1_048_576.0
        let screenshotPenalty: Double = isScreenshot ? -10.0 : 0.0
        return megapixels * 2.0 + sizeMB + screenshotPenalty
    }

    var formattedSize: String {
        ByteCountFormatter.vietnameseString(fromByteCount: fileSize)
    }

    var resolutionLabel: String {
        let maxDim = max(pixelWidth, pixelHeight)
        if maxDim >= 3840 { return "4K" }
        if maxDim >= 1920 { return "1080p" }
        if maxDim >= 1280 { return "720p" }
        return "\(pixelWidth)×\(pixelHeight)"
    }

    var formattedDuration: String {
        let totalSeconds = Int(duration.rounded())
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    var isOlderThan30Days: Bool {
        guard let date = creationDate else { return false }
        let thirtyDaysAgo = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
        return date < thirtyDaysAgo
    }

    static func == (lhs: MediaItem, rhs: MediaItem) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

/// Nhóm các ảnh trùng lặp hoặc chụp gần giống nhau.
struct DuplicateGroup: Identifiable {
    let id: String
    let items: [MediaItem]
    let bestItemID: String
    let averageDistance: Float

    var redundantItems: [MediaItem] {
        items.filter { $0.id != bestItemID }
    }

    var reclaimableBytes: Int64 {
        redundantItems.reduce(0) { $0 + $1.fileSize }
    }

    var formattedDate: String {
        guard let date = items.first?.creationDate else { return "Không rõ ngày" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "vi_VN")
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
}

/// Danh mục dọn dẹp chính của ứng dụng.
enum CleanupCategory: String, CaseIterable, Identifiable {
    case duplicates
    case screenshots
    case largeVideos

    var id: String { rawValue }

    var title: String {
        switch self {
        case .duplicates: return "Ảnh trùng lặp"
        case .screenshots: return "Ảnh chụp màn hình"
        case .largeVideos: return "Video dung lượng lớn"
        }
    }

    var subtitle: String {
        switch self {
        case .duplicates: return "Tự động giữ ảnh sắc nét nhất"
        case .screenshots: return "Ảnh chụp màn hình cũ & tạm thời"
        case .largeVideos: return "Video chiếm nhiều bộ nhớ nhất"
        }
    }

    var systemImage: String {
        switch self {
        case .duplicates: return "photo.on.rectangle.angled"
        case .screenshots: return "camera.viewfinder"
        case .largeVideos: return "film.stack"
        }
    }
}

/// Tiến trình quét thư viện ảnh.
struct ScanProgress: Sendable {
    var phaseTitle: String
    var processed: Int
    var total: Int

    var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1.0, max(0.0, Double(processed) / Double(total)))
    }

    static let idle = ScanProgress(phaseTitle: "", processed: 0, total: 0)
}

/// Kết quả sau khi xóa thành công.
struct CleanupResult: Identifiable {
    let id = UUID()
    let deletedCount: Int
    let freedBytes: Int64
    let completedAt: Date

    var formattedFreedBytes: String {
        ByteCountFormatter.vietnameseString(fromByteCount: freedBytes)
    }
}

extension ByteCountFormatter {
    static func vietnameseString(fromByteCount bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        formatter.includesUnit = true
        formatter.isAdaptive = true
        return formatter.string(fromByteCount: max(0, bytes))
    }
}
