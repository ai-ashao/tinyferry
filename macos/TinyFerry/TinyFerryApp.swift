import SwiftUI

@main
struct TinyFerryApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra("TinyFerry", systemImage: "arrow.left.arrow.right.circle.fill") {
            MenuContentView(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}
