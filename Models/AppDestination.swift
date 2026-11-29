import Foundation

enum MainWindowIdentity: String, Codable, Hashable { case main }

enum AppScene {
    static let mainWindowID = "main"
    static let onboardingWindowID = "onboarding"
}

enum AppDestination: String, CaseIterable, Identifiable {
    case home
    case library
    case discover
    case environment
    case maintenance
    case settings

    static let primaryDestinations: [Self] = [.home, .library, .discover, .environment, .maintenance]
    static let bottomDestinations: [Self] = [.settings]
    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .home: LocalizedStringResource("Home")
        case .library: LocalizedStringResource("Library")
        case .discover: LocalizedStringResource("Discover")
        case .environment: LocalizedStringResource("Environment")
        case .maintenance: LocalizedStringResource("Maintenance")
        case .settings: LocalizedStringResource("Settings")
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .library: "square.grid.2x2"
        case .discover: "safari"
        case .environment: "slider.horizontal.3"
        case .maintenance: "wrench.and.screwdriver"
        case .settings: "gearshape"
        }
    }
}

enum MaintenanceSubpage: String, CaseIterable, Identifiable {
    case homebrewTaps
    case terminalThemes
    case terminalPlugins

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .homebrewTaps: LocalizedStringResource("Homebrew Taps")
        case .terminalThemes: LocalizedStringResource("Terminal Themes")
        case .terminalPlugins: LocalizedStringResource("Terminal Plugins")
        }
    }
}

enum AppShellAction {
    case refresh
    case show(AppDestination)
}
