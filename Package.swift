// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Vocalis",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Vocalis", targets: ["Vocalis"])
    ],
    targets: [
        .executableTarget(
            name: "Vocalis",
            path: "Sources/Vocalis"
        )
    ]
)
