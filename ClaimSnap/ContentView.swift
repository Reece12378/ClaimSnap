import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject private var store: ReceiptStore
    @State private var showingCamera = false
    @State private var showingEntry = false
    @State private var capturedImageData: Data?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                totalCard
                if store.receipts.isEmpty {
                    emptyState
                } else {
                    receiptList
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("ClaimSnap")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingCamera = true
                    } label: {
                        Label("Add receipt", systemImage: "camera")
                    }
                }
            }
            .fullScreenCover(isPresented: $showingCamera) {
                CameraCaptureView { data in
                    capturedImageData = data
                    showingCamera = false
                    showingEntry = true
                } onCancel: {
                    showingCamera = false
                }
            }
            .sheet(isPresented: $showingEntry) {
                if let data = capturedImageData {
                    ClaimEntryView(imageData: data) {
                        capturedImageData = nil
                    }
                    .environmentObject(store)
                }
            }
            .alert("Something went wrong", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private var totalCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("TOTAL TO CLAIM")
                .font(.caption.weight(.bold))
                .tracking(1.2)
                .foregroundStyle(.white.opacity(0.8))
            Text(store.total, format: .currency(code: Locale.current.currency?.identifier ?? "GBP"))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text("\(store.receipts.count) saved receipt\(store.receipts.count == 1 ? "" : "s")")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .background(
            LinearGradient(colors: [Color.indigo, Color.blue],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .padding()
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No receipts yet", systemImage: "receipt")
        } description: {
            Text("Take a photo of your first receipt and enter the amount you want to claim.")
        } actions: {
            Button {
                showingCamera = true
            } label: {
                Label("Photograph a receipt", systemImage: "camera")
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxHeight: .infinity)
    }

    private var receiptList: some View {
        List {
            Section("RECEIPT HISTORY") {
                ForEach(store.receipts) { receipt in
                    ReceiptRow(receipt: receipt)
                        .environmentObject(store)
                }
                .onDelete { offsets in
                    let items = offsets.map { store.receipts[$0] }
                    items.forEach(store.delete)
                }
            }
        }
        .listStyle(.insetGrouped)
    }
}

private struct ReceiptRow: View {
    @EnvironmentObject private var store: ReceiptStore
    let receipt: Receipt

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let image = UIImage(contentsOfFile: store.imageURL(for: receipt).path) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "receipt")
                        .resizable()
                        .scaledToFit()
                        .padding(12)
                        .foregroundStyle(.secondary)
                        .background(Color(.secondarySystemBackground))
                }
            }
            .frame(width: 62, height: 76)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 5) {
                Text(receipt.claimAmount, format: .currency(code: Locale.current.currency?.identifier ?? "GBP"))
                    .font(.headline)
                Text(receipt.capturedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !receipt.note.isEmpty {
                    Text(receipt.note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }
}

private struct ClaimEntryView: View {
    @EnvironmentObject private var store: ReceiptStore
    @Environment(\.dismiss) private var dismiss
    let imageData: Data
    let onSaved: () -> Void

    @State private var amountText = ""
    @State private var note = ""
    @State private var saveError: String?

    private var parsedAmount: Decimal? {
        let normalized = amountText.replacingOccurrences(of: ",", with: ".")
        guard !normalized.isEmpty else { return nil }
        return Decimal(string: normalized, locale: Locale(identifier: "en_GB"))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("RECEIPT PHOTO") {
                    if let image = UIImage(data: imageData) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 230)
                            .frame(maxWidth: .infinity)
                    }
                    Label("Captured \(Date.now.formatted(date: .abbreviated, time: .shortened))",
                          systemImage: "calendar")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("CLAIM DETAILS") {
                    HStack {
                        Text(Locale.current.currencySymbol ?? "£")
                        TextField("0.00", text: $amountText)
                            .keyboardType(.decimalPad)
                    }
                    TextField("Note (optional)", text: $note)
                }

                Section {
                    Button("Save receipt") { save() }
                        .frame(maxWidth: .infinity)
                        .disabled(parsedAmount == nil || parsedAmount! <= 0)
                } footer: {
                    Text("Enter the amount you intend to claim. The running total updates when you save.")
                }
            }
            .navigationTitle("New claim")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        onSaved()
                        dismiss()
                    }
                }
            }
            .alert("Unable to save receipt", isPresented: Binding(
                get: { saveError != nil },
                set: { if !$0 { saveError = nil } }
            )) {
                Button("OK", role: .cancel) { saveError = nil }
            } message: {
                Text(saveError ?? "")
            }
        }
    }

    private func save() {
        guard let amount = parsedAmount, amount > 0 else { return }
        do {
            try store.addReceipt(imageData: imageData, amount: amount, note: note)
            onSaved()
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}
