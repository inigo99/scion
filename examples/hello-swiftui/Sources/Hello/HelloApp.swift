import SwiftUI

@main
struct HelloApp: App {
    var body: some Scene {
        WindowGroup("Hello from Linux") {
            ContentView()
        }
    }
}

extension EnvironmentValues {
    @Entry var greeting: String = "Built on Linux, running with Scion"
}

struct ContentView: View {
    @Environment(\.greeting) private var greeting
    @State private var count = 0

    var body: some View {
        VStack(spacing: 16) {
            Text(greeting)
                .font(.title2)
            Text("\(greeting.split(separator: #/\s+/#).count) words")
            Button("Clicked \(count) times") { count += 1 }
        }
        .padding(40)
    }
}

#Preview {
    ContentView()
}
