import SwiftUI

@main
struct CleanSnapApp: App {
    @State private var viewModel = CleanerViewModel()

    var body: some Scene {
        WindowGroup {
            DashboardView(viewModel: viewModel)
                .tint(Color.blue)
        }
    }
}
