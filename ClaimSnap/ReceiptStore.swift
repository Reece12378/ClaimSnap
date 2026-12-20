import Foundation
import SwiftUI

@MainActor
final class ReceiptStore: ObservableObject {
    @Published private(set) var receipts: [Receipt] = []

    private let fileManager = FileManager.default
    private let metadataFileName = "receipts.json"

    init() {
        load()
    }

    var total: Decimal {
        receipts.reduce(Decimal.zero) { $0 + $1.claimAmount }
    }

    func imageURL(for receipt: Receipt) -> URL {
        receiptsDirectory.appendingPathComponent(receipt.imageFileName)
    }

    func addReceipt(imageData: Data, amount: Decimal, note: String) throws {
        try fileManager.createDirectory(at: receiptsDirectory,
                                       withIntermediateDirectories: true)
        let imageName = "\(UUID().uuidString).jpg"
        let imageURL = receiptsDirectory.appendingPathComponent(imageName)
        try imageData.write(to: imageURL, options: .atomic)

        let receipt = Receipt(imageFileName: imageName,
                              capturedAt: .now,
                              claimAmount: amount,
                              note: note)
        receipts.insert(receipt, at: 0)

        do {
            try save()
        } catch {
            receipts.removeAll { $0.id == receipt.id }
            try? fileManager.removeItem(at: imageURL)
            throw error
        }
    }

    func delete(_ receipt: Receipt) {
        receipts.removeAll { $0.id == receipt.id }
        try? fileManager.removeItem(at: imageURL(for: receipt))
        try? save()
    }

    private var receiptsDirectory: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Receipts", isDirectory: true)
    }

    private var metadataURL: URL {
        receiptsDirectory.appendingPathComponent(metadataFileName)
    }

    private func load() {
        do {
            let data = try Data(contentsOf: metadataURL)
            receipts = try JSONDecoder().decode([Receipt].self, from: data)
        } catch {
            receipts = []
        }
    }

    private func save() throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(receipts)
        try data.write(to: metadataURL, options: .atomic)
    }
}
