import Foundation

/// Đọc dung lượng bộ nhớ thực tế của iPhone qua FileManager/URLResourceValues.
struct StorageInfoService {
    func fetchStorageOverview() -> StorageOverview {
        let homeURL = URL(fileURLWithPath: NSHomeDirectory())

        do {
            let values = try homeURL.resourceValues(forKeys: [
                .volumeTotalCapacityKey,
                .volumeAvailableCapacityForImportantUsageKey,
                .volumeAvailableCapacityKey
            ])

            let total = Int64(values.volumeTotalCapacity ?? 0)
            let availableImportant = values.volumeAvailableCapacityForImportantUsage
            let availableStandard = values.volumeAvailableCapacity.map(Int64.init)
            let available = availableImportant ?? availableStandard ?? 0

            return StorageOverview(totalBytes: total, availableBytes: available)
        } catch {
            return StorageOverview(totalBytes: 0, availableBytes: 0)
        }
    }
}
