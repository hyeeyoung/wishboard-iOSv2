// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription


let package = Package(
    name: "ApplicationLibrary",
    platforms: [
        // 믹스패널 SDK 가 iOS 15 이상을 요구합니다. 앱 배포 타깃은 17.2 라 영향이 없습니다.
        .iOS(.v15)
    ],
    products: [
        .library(
            name: "ApplicationLibrary",
            targets: ["ApplicationLibrary"]),
    ],
    dependencies: [
        .package(url: "https://github.com/SnapKit/SnapKit.git", from: "5.0.0"),
        .package(url: "https://github.com/devxoul/Then.git", from: "2.7.0"),
        .package(url: "https://github.com/firebase/firebase-ios-sdk.git", from: "10.0.0"),
        .package(url: "https://github.com/airbnb/lottie-spm.git", from: "4.5.0"),
        .package(url: "https://github.com/onevcat/Kingfisher.git", from: "8.0.0"),
        .package(url: "https://github.com/guoyingtao/Mantis.git", from: "2.28.0"),
        .package(url: "https://github.com/mixpanel/mixpanel-swift.git", from: "7.1.0"),
        .package(url: "https://github.com/googleads/swift-package-manager-google-mobile-ads.git", from: "13.13.0"),
    ],
    targets: [
        .target(
            name: "ApplicationLibrary",
            dependencies: ["SnapKit", "Then", "Kingfisher", "Mantis",
                           .product(name: "Mixpanel", package: "mixpanel-swift"),
                           .product(name: "FirebaseMessaging", package: "firebase-ios-sdk"),
                           .product(name: "FirebaseAnalytics", package: "firebase-ios-sdk"),
                           .product(name: "FirebaseCrashlytics", package: "firebase-ios-sdk"),
                           .product(name: "Lottie", package: "lottie-spm"),
                           .product(name: "GoogleMobileAds", package: "swift-package-manager-google-mobile-ads"),
                          ]),
        .testTarget(
            name: "ApplicationLibraryTests",
            dependencies: ["ApplicationLibrary"]),
    ]
)
