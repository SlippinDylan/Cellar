import SwiftUI

struct AppCommands: Commands {
    @FocusedValue(\.catalogSearchAction) private var catalogSearchAction
    @FocusedValue(\.batchInstallAction) private var batchInstallAction
    @FocusedValue(\.packageUpdateActions) private var packageUpdateActions
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var model: AppModel
    @ObservedObject var updateController: ApplicationUpdateController
    @ObservedObject var onboardingState: OnboardingState

    init(model: AppModel, updateController: ApplicationUpdateController, onboardingState: OnboardingState) {
        self.model = model
        self.updateController = updateController
        self.onboardingState = onboardingState
    }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {}
        CommandGroup(replacing: .appInfo) {
            Button("About Cellar") {
                model.selectedSettingsCategory = .about
                model.showDestination(.settings) { openWindow(id: $0, value: $1) }
            }
            .disabled(!onboardingState.isCompleted || model.activeModalCount > 0)
        }
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { updateController.checkForUpdates() }
                .disabled(!updateController.canCheckForUpdates)
        }
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") {
                model.showMenuDestination(.settings) { openWindow(id: $0, value: $1) }
            }
            .keyboardShortcut(",", modifiers: .command)
            .disabled(!onboardingState.isCompleted || model.activeModalCount > 0)
        }
        CommandMenu("Go") {
            ForEach(AppDestination.allCases) { destination in
                Button {
                    model.showMenuDestination(destination) { openWindow(id: $0, value: $1) }
                } label: { Text(destination.title) }
                    .disabled(!onboardingState.isCompleted || model.activeModalCount > 0)
            }
        }
        CommandGroup(after: .toolbar) {
            Button("Find") { catalogSearchAction?() }
                .keyboardShortcut("f", modifiers: .command)
                .disabled(catalogSearchAction == nil)
            Button("Batch Install") { batchInstallAction?() }
                .disabled(model.selectedDestination != .discover || batchInstallAction == nil || model.isBusy
                          || (!model.discoverContext.homebrewAvailable && model.discoverContext.npm == nil))
            Button("Update All") { packageUpdateActions?.updateAll() }
                .disabled(model.selectedDestination != .library || packageUpdateActions?.canUpdateAll != true || model.isBusy)
            Button("Check for Package Updates") { packageUpdateActions?.checkUpdates() }
                .disabled(model.selectedDestination != .library || packageUpdateActions == nil || model.isBusy || model.refreshedAt == nil)
            Button("Refresh") { Task { await model.performShellAction(.refresh) } }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(model.isBusy)
        }
    }
}

extension AppModel {
    func showMenuDestination(_ destination: AppDestination, presentMainWindow: (String, MainWindowIdentity) -> Void) {
        if destination == .settings && selectedSettingsCategory == .about {
            selectedSettingsCategory = .general
        }
        showDestination(destination, presentMainWindow: presentMainWindow)
    }
}
