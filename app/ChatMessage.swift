import Foundation

struct ChatMessage: Codable, Identifiable, Equatable {
    var id = UUID()
    var senderID: String
    var senderName: String
    var text: String
    var date = Date()
}
