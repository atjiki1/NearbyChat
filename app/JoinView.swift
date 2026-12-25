import SwiftUI

struct JoinView: View {
    @EnvironmentObject private var chat: ChatService
    @AppStorage("nickname") private var nickname = ""
    @AppStorage("room") private var room = ""

    private var canJoin: Bool {
        !nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !room.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("내 이름") {
                    TextField("예: 민수", text: $nickname)
                }
                Section {
                    TextField("예: 캠핑", text: $room)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                } header: {
                    Text("방 이름")
                } footer: {
                    Text("같은 방 이름을 입력한 근처 기기끼리 자동으로 연결돼요. 방 이름은 비밀번호가 아니에요.")
                }
                Section {
                    Button("들어가기") {
                        chat.join(name: nickname, room: room)
                    }
                    .frame(maxWidth: .infinity)
                    .disabled(!canJoin)
                } footer: {
                    Text("인터넷은 없어도 되지만 Wi-Fi는 켜 두세요.")
                }
            }
            .navigationTitle("근처 채팅")
        }
    }
}
