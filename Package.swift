// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "imap",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(
            name: "IMAP",
            targets: ["IMAP"]
        ),
        .library(
            name: "IMAP Network Foundation Integration",
            targets: ["IMAP Network Foundation Integration"]
        ),
        .library(
            name: "IMAP Test Support",
            targets: ["IMAP Test Support"]
        ),
    ],
    traits: [
        .trait(name: "Network")
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/byte", branch: "main"),
        .package(url: "https://github.com/rule-codes/interface", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-3501", branch: "main", traits: ["Coder"]),
        .package(url: "https://github.com/rule-codes/ietf-rfc-9051", branch: "main", traits: ["Coder"]),
        .package(url: "https://github.com/rule-codes/ietf-rfc-3986", branch: "main", traits: ["Coder"]),
        .package(url: "https://github.com/rule-codes/ascii", branch: "main"),
        .package(url: "https://github.com/rule-codes/standard-library-extensions", branch: "main"),
    ],
    targets: [
        .target(
            name: "IMAP",
            dependencies: [
                .product(name: "Byte", package: "byte"),
                .product(name: "IETF RFC 3501", package: "ietf-rfc-3501"),
                .product(name: "IETF RFC 9051", package: "ietf-rfc-9051"),
                .product(name: "Interface", package: "interface"),
            ]
        ),
        .target(
            name: "IMAP Test Support",
            dependencies: [
                .target(name: "IMAP"),
                .product(name: "Byte Test Support", package: "byte"),
                .product(name: "IETF RFC 3501", package: "ietf-rfc-3501"),
                .product(name: "IETF RFC 9051", package: "ietf-rfc-9051"),
            ]
        ),
        .target(
            name: "IMAP Network Foundation Integration",
            dependencies: [
                .target(name: "IMAP"),
                .product(name: "ASCII", package: "ascii", condition: .when(traits: ["Network"])),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Network"])),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986", condition: .when(traits: ["Network"])),
            ]
        ),
        .testTarget(
            name: "IMAP Tests",
            dependencies: [
                .target(name: "IMAP"),
                .target(name: "IMAP Test Support"),
                .product(name: "Byte", package: "byte"),
                .product(name: "IETF RFC 9051", package: "ietf-rfc-9051"),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions"),
            ]
        ),
        .testTarget(
            name: "IMAP Test Support Tests",
            dependencies: [
                .target(name: "IMAP"),
                .target(name: "IMAP Test Support"),
                .product(name: "Byte", package: "byte"),
                .product(name: "IETF RFC 9051", package: "ietf-rfc-9051"),
                .product(name: "Interface", package: "interface"),
                .product(name: "Interface Test Support", package: "interface"),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions"),
            ]
        ),
        .testTarget(
            name: "IMAP Network Foundation Integration Tests",
            dependencies: [
                .target(name: "IMAP"),
                .target(name: "IMAP Network Foundation Integration"),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986", condition: .when(traits: ["Network"])),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions", condition: .when(traits: ["Network"])),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
