import KeyboardShortcuts

extension KeyboardShortcuts.Name {
    @MainActor
    static let toggleTimer = Self("toggleTimer", initial: .init(.p, modifiers: [.control, .option, .command]))

    @MainActor
    static let showTimer = Self("showTimer", initial: .init(.t, modifiers: [.control, .option, .command]))

    @MainActor
    static let showActivity = Self("showActivity", initial: .init(.a, modifiers: [.control, .option, .command]))
}

@MainActor
enum InterphaseShortcuts {
    static func install(
        toggle: @escaping () -> Void,
        showTimer: @escaping () -> Void,
        showActivity: @escaping () -> Void
    ) {
        KeyboardShortcuts.onKeyUp(for: .toggleTimer, action: toggle)
        KeyboardShortcuts.onKeyUp(for: .showTimer, action: showTimer)
        KeyboardShortcuts.onKeyUp(for: .showActivity, action: showActivity)
    }
}
