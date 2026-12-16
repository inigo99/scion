import SwiftUI

@main
struct HelloApp: App {
    var body: some Scene {
        WindowGroup("Hello from Linux") {
            ContentView()
        }
    }
}

struct ContentView: View {
    @State private var count = 0

    var body: some View {
        VStack(spacing: 16) {
            Text("Built on Linux, running with Scion")
                .font(.title2)
            Button("Clicked \(count) times") { count += 1 }
        }
        .padding(40)
    }
}
