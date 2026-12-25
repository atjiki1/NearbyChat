import SwiftUI

@main
struct NearbyChatApp: App {
    @StateObject private var chat = ChatService()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if chat.isInRoom {
                    ChatView()
                } else {
                    JoinView()
                }
            }
            .environmentObject(chat)
            .onChange(of: scenePhase) { _, phase in
                // 앱이 화면에서 내려가면 연결이 끊기므로, 돌아왔을 때 다시 연결한다.
                if phase == .background { chat.pause() }
                if phase == .active { chat.resume() }
            }
        }
    }
}
