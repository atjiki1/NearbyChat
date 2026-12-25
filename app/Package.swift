// swift-tools-version: 5.9

import PackageDescription
import AppleProductTypes

let package = Package(
    name: "NearbyChat",
    platforms: [
        .iOS("17.0")
    ],
    products: [
        .iOSApplication(
            name: "NearbyChat",
            targets: ["AppModule"],
            bundleIdentifier: "com.example.nearbychat",
            displayVersion: "1.0",
            bundleVersion: "1",
            supportedDeviceFamilies: [
                .pad,
                .phone
            ],
            supportedInterfaceOrientations: [
                .portrait,
                .landscapeRight,
                .landscapeLeft,
                .portraitUpsideDown(.when(deviceFamilies: [.pad]))
            ],
            capabilities: [
                .localNetwork(
                    purposeString: "근처에 있는 아이폰, 아이패드와 채팅하기 위해 사용합니다.",
                    bonjourServiceTypes: ["_nearbychat._tcp", "_nearbychat._udp"]
                )
            ]
        )
    ],
    targets: [
        .executableTarget(
            name: "AppModule",
            path: "."
        )
    ]
)
