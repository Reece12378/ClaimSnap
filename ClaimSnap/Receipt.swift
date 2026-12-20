import Foundation

struct Receipt: Identifiable, Codable {
    let id: UUID
    let imageFileName: String
    let capturedAt: Date
    var claimAmount: Decimal
    var note: String

    init(imageFileName: String, capturedAt: Date = .now,
         claimAmount: Decimal, note: String = "") {
        self.id = UUID()
        self.imageFileName = imageFileName
        self.capturedAt = capturedAt
        self.claimAmount = claimAmount
        self.note = note
    }
}
