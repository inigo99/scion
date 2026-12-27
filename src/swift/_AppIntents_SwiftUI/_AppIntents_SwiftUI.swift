// _AppIntents_SwiftUI: what SwiftUI gains with AppIntents, a button that performs an intent.
import AppIntents
import SwiftUI

extension Button {
    public init<I: AppIntent>(intent: I, @ViewBuilder label: () -> Label) {
        self.init(action: { Task { _ = try? await intent.perform() } }, label: label)
    }
}
