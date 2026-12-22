# CleanSnap — Ứng dụng dọn ảnh & video trên iPhone (SwiftUI)

Ứng dụng iOS native viết bằng **SwiftUI**, **PhotoKit**, **Apple Vision** và **AVKit** giúp phát hiện và dọn dẹp ảnh trùng lặp, ảnh chụp màn hình và video dung lượng lớn hoàn toàn trực tiếp trên thiết bị.

## Tính năng chính

- **Theo dõi bộ nhớ iPhone thực tế**: Đọc dung lượng đã dùng và còn trống từ hệ thống tệp iOS (`URLResourceValues`).
- **Nhận diện ảnh trùng lặp & chụp liên tiếp bằng Apple Vision**: Dùng `VNGenerateImageFeaturePrintRequest` phân tích đặc trưng ảnh cục bộ ngay trên iPhone, gom nhóm ảnh giống nhau và tự động gắn nhãn **Tốt nhất** cho ảnh có độ phân giải và chất lượng cao nhất để giữ lại.
- **Dọn ảnh chụp màn hình**: Tách riêng toàn bộ ảnh chụp màn hình (`PHAssetMediaSubtype.photoScreenshot`) kèm bộ lọc **Cũ hơn 30 ngày** để xóa nhanh.
- **Quản lý video dung lượng lớn**: Liệt kê các video lớn nhất (có thể tùy chỉnh ngưỡng MB), xem trước trực tiếp bằng `AVKit` trước khi xóa.
- **Dọn dẹp thông minh (Smart Clean)**: Tự động đề xuất các bản sao trùng lặp và ảnh chụp màn hình cũ trên 30 ngày (tắt mặc định video lớn để tránh xóa nhầm).
- **An toàn & tuân thủ App Store**: Mọi mục xóa thông qua `PHAssetChangeRequest.deleteAssets` đều được chuyển vào mục **Đã xóa gần đây** trong ứng dụng Ảnh (khôi phục được trong 30 ngày).

## Yêu cầu hệ thống

- macOS với **Xcode 15.0+** (khuyến nghị Xcode 16+)
- iPhone chạy **iOS 17.0+** (hoặc iOS Simulator)

## Cách mở và cài lên iPhone

1. Mở tệp `CleanSnap.xcodeproj` bằng **Xcode** (hoặc chạy `xcodegen generate` nếu dùng `project.yml`).
2. Chọn target **CleanSnap** → tab **Signing & Capabilities**.
3. Chọn **Team** Apple ID của bạn và đổi **Bundle Identifier** thành một tên duy nhất (ví dụ: `com.tenban.cleansnap`).
4. Kết nối iPhone qua cáp USB, chọn thiết bị trên thanh công cụ Xcode và nhấn **Run (`⌘R`)**.
5. Khi mở app lần đầu, nhấn **Cấp quyền & Quét ngay** và chọn **Cho phép truy cập đầy đủ** để quét toàn bộ thư viện ảnh.

## Cấu trúc mã nguồn

```text
CleanSnap/
├── CleanSnap.xcodeproj/          # Dự án Xcode sẵn sàng mở trực tiếp
├── project.yml                   # Cấu hình XcodeGen (tùy chọn)
└── CleanSnap/
    ├── CleanSnapApp.swift        # Điểm khởi chạy SwiftUI App
    ├── Models/
    │   └── CleanupModels.swift   # StorageOverview, MediaItem, DuplicateGroup...
    ├── Services/
    │   ├── StorageInfoService.swift   # Đọc dung lượng bộ nhớ thiết bị
    │   └── PhotoScannerService.swift  # PhotoKit + Vision feature print scanner
    ├── ViewModels/
    │   └── CleanerViewModel.swift     # Quản lý trạng thái quét, chọn & xóa
    ├── Views/
    │   ├── Components/
    │   │   └── AssetThumbnailView.swift
    │   ├── DashboardView.swift        # Màn hình tổng quan & cài đặt quét
    │   ├── DuplicatesView.swift       # Gom nhóm ảnh trùng lặp
    │   ├── ScreenshotsView.swift      # Lưới ảnh chụp màn hình + lọc 30 ngày
    │   ├── LargeVideosView.swift      # Danh sách video lớn + trình phát AVKit
    │   └── SmartCleanSheet.swift      # Trợ lý dọn dẹp 1 chạm
    └── Resources/
        ├── Info.plist                 # Quyền truy cập Thư viện Ảnh
        └── Assets.xcassets/
```
