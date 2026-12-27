// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TohoStudio",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "TohoStudio",
            targets: ["TohoStudio"]
        ),
        .library(
            name: "TohoCore",
            targets: ["TohoCore"]
        )
    ],
    targets: [
        // MARK: - Common Core (Software/Program)
        .target(
            name: "TohoCore",
            dependencies: [],
            path: "Program/Swift",
            resources: [
                .copy("Resources")
            ]
        ),

        // MARK: - 6 Built-in Base Software Modules
        .target(
            name: "MovieMakerModule",
            dependencies: ["TohoCore"],
            path: "MovieMaker/Programs/Swift"
        ),
        .target(
            name: "CharacterMakerModule",
            dependencies: ["TohoCore"],
            path: "CharacterMaker/Programs/Swift"
        ),
        .target(
            name: "SoundMakerModule",
            dependencies: ["TohoCore"],
            path: "SoundMaker/Programs/Swift"
        ),
        .target(
            name: "GameMakerModule",
            dependencies: ["TohoCore"],
            path: "GameMaker/Programs/Swift"
        ),
        .target(
            name: "SlidesScenarioMakerModule",
            dependencies: ["TohoCore"],
            path: "Slides&ScenarioMaker/Programs/Swift"
        ),
        .target(
            name: "AssetStudioModule",
            dependencies: ["TohoCore"],
            path: "AssetStudio/Programs/Swift"
        ),

        // MARK: - PaidProgram & App Extension Modules
        .target(
            name: "PaidAppExtensionModule",
            dependencies: ["TohoCore"],
            path: "PaidProgram/App_Extension/Programs/Swift"
        ),
        .target(
            name: "PaidProgramModule",
            dependencies: ["TohoCore", "PaidAppExtensionModule"],
            path: "PaidProgram/Program/Swift"
        ),

        // MARK: - 11 MiniApps Modules
        .target(
            name: "TohoAIStudioModule",
            dependencies: ["TohoCore"],
            path: "MiniApps/TohoAIStudio/Programs/Swift"
        ),
        .target(
            name: "StoreModule",
            dependencies: ["TohoCore", "PaidProgramModule"],
            path: "MiniApps/Store/Program/Swift"
        ),
        .target(
            name: "CloudAlignmentModule",
            dependencies: ["TohoCore"],
            path: "MiniApps/CloudAlignment/Program/Swift"
        ),
        .target(
            name: "StoragePerformanceSaverModule",
            dependencies: ["TohoCore"],
            path: "MiniApps/Storage&PerformanceSaver/Program/Swift"
        ),
        .target(
            name: "LanguageAreaModule",
            dependencies: ["TohoCore"],
            path: "MiniApps/Language&Area/Program/Swift"
        ),
        .target(
            name: "AquesTalkModule",
            dependencies: ["TohoCore"],
            path: "MiniApps/AquesTalk/Program/Swift"
        ),
        .target(
            name: "SecurityToolsModule",
            dependencies: ["TohoCore"],
            path: "MiniApps/SecurityTools/Program/Swift"
        ),
        .target(
            name: "BrowzerModule",
            dependencies: ["TohoCore"],
            path: "MiniApps/Browzer/Program/Swift"
        ),
        .target(
            name: "PolicyCheckerModule",
            dependencies: ["TohoCore"],
            path: "MiniApps/PolicyChecker/Program/Swift"
        ),
        .target(
            name: "RreseterModule",
            dependencies: ["TohoCore"],
            path: "MiniApps/Rreseter/Program/Swift"
        ),
        .target(
            name: "UpdateModule",
            dependencies: ["TohoCore"],
            path: "MiniApps/Update/Program/Swift"
        ),

        // MARK: - Main Executable Entry (Software/Program/App)
        .executableTarget(
            name: "TohoStudio",
            dependencies: [
                "TohoCore",
                "MovieMakerModule",
                "CharacterMakerModule",
                "SoundMakerModule",
                "GameMakerModule",
                "SlidesScenarioMakerModule",
                "AssetStudioModule",
                "PaidAppExtensionModule",
                "PaidProgramModule",
                "TohoAIStudioModule",
                "StoreModule",
                "CloudAlignmentModule",
                "StoragePerformanceSaverModule",
                "LanguageAreaModule",
                "AquesTalkModule",
                "SecurityToolsModule",
                "BrowzerModule",
                "PolicyCheckerModule",
                "RreseterModule",
                "UpdateModule"
            ],
            path: "Program/App"
        ),

        // MARK: - Unit Tests (Software/Program/Tests)
        .testTarget(
            name: "TohoStudioTests",
            dependencies: [
                "TohoCore",
                "PaidAppExtensionModule",
                "PaidProgramModule"
            ],
            path: "Program/Tests"
        )
    ]
)
