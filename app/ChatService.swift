import Foundation
import MultipeerConnectivity

/// 통신 담당. 같은 방 이름을 쓰는 근처 기기를 찾아 자동으로 연결한다.
/// 모든 @Published 값은 메인 스레드에서만 바꾼다.
final class ChatService: NSObject, ObservableObject {
    @Published private(set) var isInRoom = false
    @Published private(set) var roomName = ""
    @Published private(set) var messages: [ChatMessage] = []
    @Published private(set) var connectedNames: [String] = []
    @Published var errorText: String?

    /// 이 기기를 구분하는 값. 앱을 켤 때마다 새로 만든다.
    let myID = UUID().uuidString

    private let serviceType = "nearbychat"
    private var peerID: MCPeerID?
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var foundPeers: [MCPeerID: String] = [:]   // 찾은 기기 → 그 기기의 myID
    private var connectingPeers: Set<MCPeerID> = []
    private var retryTimer: Timer?

    // MARK: - 방 들어가기 / 나가기

    func join(name: String, room: String) {
        let cleanName = Self.clean(name, maxBytes: 60)
        let cleanRoom = Self.clean(room, maxBytes: 120)
        guard !cleanName.isEmpty, !cleanRoom.isEmpty else { return }

        peerID = MCPeerID(displayName: cleanName)
        roomName = cleanRoom
        messages = []
        errorText = nil
        isInRoom = true
        startNetworking()
    }

    func leave() {
        stopNetworking()
        isInRoom = false
        messages = []
    }

    func pause() {
        if isInRoom { stopNetworking() }
    }

    func resume() {
        if isInRoom && session == nil { startNetworking() }
    }

    // MARK: - 보내기

    /// 보내기에 성공하면 true. 실패하면 입력한 글을 지우지 않도록 false를 돌려준다.
    func send(_ text: String) -> Bool {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, let session, let peerID else { return false }
        guard !session.connectedPeers.isEmpty else {
            errorText = "아직 연결된 사람이 없어요."
            return false
        }
        let message = ChatMessage(senderID: myID, senderName: peerID.displayName, text: body)
        do {
            let data = try JSONEncoder().encode(message)
            try session.send(data, toPeers: session.connectedPeers, with: .reliable)
            messages.append(message)
            errorText = nil
            return true
        } catch {
            errorText = "보내지 못했어요. 다시 시도해 주세요."
            return false
        }
    }

    // MARK: - 연결 관리

    private func startNetworking() {
        guard let peerID else { return }

        let session = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self
        self.session = session

        let advertiser = MCNearbyServiceAdvertiser(
            peer: peerID,
            discoveryInfo: ["id": myID, "room": roomName],
            serviceType: serviceType
        )
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()
        self.advertiser = advertiser

        let browser = MCNearbyServiceBrowser(peer: peerID, serviceType: serviceType)
        browser.delegate = self
        browser.startBrowsingForPeers()
        self.browser = browser

        // 연결이 실패하거나 끊긴 기기에 주기적으로 다시 연결을 시도한다.
        retryTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            self?.inviteFoundPeers()
        }
    }

    private func stopNetworking() {
        retryTimer?.invalidate()
        retryTimer = nil
        advertiser?.stopAdvertisingPeer()
        advertiser = nil
        browser?.stopBrowsingForPeers()
        browser = nil
        session?.delegate = nil
        session?.disconnect()
        session = nil
        foundPeers = [:]
        connectingPeers = []
        connectedNames = []
    }

    private func inviteFoundPeers() {
        guard let session, let browser else { return }
        for (peer, otherID) in foundPeers {
            // 양쪽이 동시에 초대하면 충돌하므로 ID가 작은 쪽만 초대한다.
            guard myID < otherID,
                  !session.connectedPeers.contains(peer),
                  !connectingPeers.contains(peer) else { continue }
            browser.invitePeer(
                peer,
                to: session,
                withContext: Data(roomName.utf8),
                timeout: 10
            )
        }
    }

    /// 앞뒤 공백을 없애고, 애플이 정한 길이 제한을 넘지 않게 자른다.
    private static func clean(_ text: String, maxBytes: Int) -> String {
        var result = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
        while result.utf8.count > maxBytes { result.removeLast() }
        return result
    }
}

// MARK: - 연결 상태와 메시지 받기

extension ChatService: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            guard session === self.session else { return }
            if state == .connecting {
                self.connectingPeers.insert(peerID)
            } else {
                self.connectingPeers.remove(peerID)
            }
            self.connectedNames = session.connectedPeers.map(\.displayName).sorted()
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let message = try? JSONDecoder().decode(ChatMessage.self, from: data) else { return }
        DispatchQueue.main.async {
            guard session === self.session,
                  !self.messages.contains(where: { $0.id == message.id }) else { return }
            self.messages.append(message)
        }
    }

    // 첫 버전에서는 쓰지 않지만 반드시 있어야 하는 함수들 (사진, 파일 전송용)
    func session(_ session: MCSession, didReceive stream: InputStream,
                 withName streamName: String, fromPeer peerID: MCPeerID) {}

    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String,
                 fromPeer peerID: MCPeerID, with progress: Progress) {}

    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String,
                 fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

// MARK: - 초대 받기

extension ChatService: MCNearbyServiceAdvertiserDelegate {
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser,
                    didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?,
                    invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        DispatchQueue.main.async {
            let sameRoom = context == Data(self.roomName.utf8)
            let accept = sameRoom && advertiser === self.advertiser && self.session != nil
            invitationHandler(accept, accept ? self.session : nil)
        }
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser,
                    didNotStartAdvertisingPeer error: Error) {
        showPermissionError()
    }
}

// MARK: - 근처 기기 찾기

extension ChatService: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID,
                 withDiscoveryInfo info: [String: String]?) {
        DispatchQueue.main.async {
            guard browser === self.browser,
                  let otherID = info?["id"], otherID != self.myID,
                  info?["room"] == self.roomName else { return }
            self.foundPeers[peerID] = otherID
            self.inviteFoundPeers()
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async {
            guard browser === self.browser else { return }
            self.foundPeers[peerID] = nil
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        showPermissionError()
    }

    private func showPermissionError() {
        DispatchQueue.main.async {
            self.errorText = "근처 기기를 찾을 수 없어요. 설정 앱에서 이 앱의 '로컬 네트워크' 권한을 켜 주세요."
        }
    }
}
