import SwiftUI

@main struct MyApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var model: AppModel
    private let launchArguments: LaunchArguments

    init() {
        let launchArguments = LaunchArguments()
        self.launchArguments = launchArguments
        // UI tests (throwaway defaults suite) were written against the Polish interface and `Ciemnia/`.
        if launchArguments.defaultsSuite != nil {
            launchArguments.defaults.register(defaults: ["ui.language": "pl", "folders.darkroom": "Ciemnia"])
        }
        _model = State(initialValue: AppModel(defaults: launchArguments.defaults))
    }

    var body: some Scene {
        // One window: Photo Sift shows one folder at a time, and a photo opened from Finder replaces it.
        Window("Photo Sift", id: "main") {
            MainWindow()
                .environment(model)
                .environment(model.viewState)
                .preferredColorScheme(.dark)
                .frame(minWidth: 1240, minHeight: 640)
                .onAppear {
                    model.start(opening: launchArguments.openFolderURL)
                    appDelegate.attach(model)
                }
        }
        .defaultSize(width: 1400, height: 880)
        .commands { PhotoCommands(model: model) }
        Settings {
            SettingsView()
                .environment(model)
                .id(model.language)
        }
    }
}
