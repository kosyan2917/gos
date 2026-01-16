//
//  ContentView.swift
//  gos
//
//  Created by Никита Косянков on 16.01.2026.
//

import SwiftUI
import SwiftData

@Model
final class ConversionRecord {
    var timestamp: Date
    var amount: Double
    var fromCurrency: String
    var toCurrency: String
    var result: Double

    init(timestamp: Date, amount: Double, fromCurrency: String, toCurrency: String, result: Double) {
        self.timestamp = timestamp
        self.amount = amount
        self.fromCurrency = fromCurrency
        self.toCurrency = toCurrency
        self.result = result
    }
}

@MainActor
private final class CurrencyConverterViewModel: ObservableObject {
    @Published var inputAmount: String = ""
    @Published var outputAmount: String = ""
    @Published var fromCurrency: String = "USD"
    @Published var toCurrency: String = "EUR"
    @Published var currencies: [String] = []
    @Published var lastUpdated: String = ""
    @Published var statusMessage: String = ""

    private var rates: [String: Double] = [:]
    private let rateService = ExchangeRateService()

    func onAppear() {
        if let cachedRates = rateService.loadCachedRates() {
            applyRates(cachedRates)
        }
        Task {
            await refreshRates()
        }
    }

    func refreshRates() async {
        do {
            let response = try await rateService.fetchLatestUSD()
            applyRates(response)
            statusMessage = ""
        } catch {
            if rates.isEmpty {
                statusMessage = "Failed to load rates"
            }
        }
    }

    func updateConversion() {
        guard let amount = parseAmount(inputAmount) else {
            outputAmount = ""
            return
        }

        guard !rates.isEmpty else {
            outputAmount = ""
            return
        }

        let fromRate = rate(for: fromCurrency)
        let toRate = rate(for: toCurrency)

        if fromRate == 0 || toRate == 0 {
            outputAmount = ""
            return
        }

        let usdAmount: Double
        if fromCurrency == "USD" {
            usdAmount = amount
        } else {
            usdAmount = amount / fromRate
        }

        let result: Double
        if toCurrency == "USD" {
            result = usdAmount
        } else {
            result = usdAmount * toRate
        }

        outputAmount = formatAmount(result)
    }

    func sanitizeInputAmount() {
        let sanitized = sanitizeAmountInput(inputAmount)
        if sanitized != inputAmount {
            inputAmount = sanitized
        }
    }

    func clearAndPersist(in context: ModelContext) {
        if let record = currentRecord() {
            context.insert(record)
            do {
                try context.save()
            } catch {
                statusMessage = "Failed to save history"
            }
        }

        inputAmount = ""
        outputAmount = ""
    }

    func selectRecord(_ record: ConversionRecord) {
        inputAmount = formatAmount(record.amount)
        fromCurrency = record.fromCurrency
        toCurrency = record.toCurrency
        updateConversion()
    }

    private func currentRecord() -> ConversionRecord? {
        guard let amount = parseAmount(inputAmount) else { return nil }
        guard let result = parseAmount(outputAmount) else { return nil }
        guard !fromCurrency.isEmpty, !toCurrency.isEmpty else { return nil }

        return ConversionRecord(
            timestamp: Date(),
            amount: amount,
            fromCurrency: fromCurrency,
            toCurrency: toCurrency,
            result: result
        )
    }

    private func parseAmount(_ text: String) -> Double? {
        let normalized = text.replacingOccurrences(of: ",", with: ".")
        return Double(normalized)
    }

    private func sanitizeAmountInput(_ text: String) -> String {
        let normalized = text.replacingOccurrences(of: ",", with: ".")
        var result = ""
        var hasDecimal = false

        for scalar in normalized.unicodeScalars {
            if scalar.value >= 48 && scalar.value <= 57 {
                result.append(Character(scalar))
            } else if scalar.value == 46 && !hasDecimal {
                hasDecimal = true
                if result.isEmpty {
                    result = "0"
                }
                result.append(".")
            }
        }

        return result
    }

    func formatAmount(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale.current
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 4
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }

    private func rate(for currency: String) -> Double {
        if currency == "USD" { return 1 }
        return rates[currency] ?? 0
    }

    private func applyRates(_ response: ExchangeRatesResponse) {
        rates = response.rates
        var list = Array(response.rates.keys)
        if !list.contains("USD") {
            list.append("USD")
        }
        currencies = list.sorted()
        lastUpdated = response.date

        if !currencies.contains(fromCurrency) {
            fromCurrency = "USD"
        }
        if !currencies.contains(toCurrency) {
            toCurrency = currencies.first ?? "USD"
        }

        updateConversion()
    }

    
}

struct ContentView: View {
    @StateObject private var viewModel = CurrencyConverterViewModel()
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ConversionRecord.timestamp, order: .reverse) private var history: [ConversionRecord]

    var body: some View {
        NavigationView {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    TextField("Amount", text: $viewModel.inputAmount)
                        .keyboardType(.decimalPad)
                        .textFieldStyle(.roundedBorder)

                    Picker("From", selection: $viewModel.fromCurrency) {
                        ForEach(viewModel.currencies, id: \.self) { currency in
                            Text(currency).tag(currency)
                        }
                    }
                    .pickerStyle(.menu)

                    TextField("Converted", text: $viewModel.outputAmount)
                        .textFieldStyle(.roundedBorder)
                        .disabled(true)

                    Picker("To", selection: $viewModel.toCurrency) {
                        ForEach(viewModel.currencies, id: \.self) { currency in
                            Text(currency).tag(currency)
                        }
                    }
                    .pickerStyle(.menu)

                    Button("Clear") {
                        viewModel.clearAndPersist(in: modelContext)
                    }
                    .buttonStyle(.borderedProminent)
                }

                if !viewModel.lastUpdated.isEmpty {
                    Text("Rates updated: \(viewModel.lastUpdated)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if !viewModel.statusMessage.isEmpty {
                    Text(viewModel.statusMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                List {
                    Section("History") {
                        if history.isEmpty {
                            Text("No saved conversions")
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(history) { record in
                                Button {
                                    viewModel.selectRecord(record)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text("\(viewModel.formatAmount(record.amount)) \(record.fromCurrency) -> \(viewModel.formatAmount(record.result)) \(record.toCurrency)")
                                            Text(record.timestamp.formatted(date: .abbreviated, time: .shortened))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .padding()
            .navigationTitle("Currency Converter")
            .onAppear { viewModel.onAppear() }
            .onChange(of: viewModel.inputAmount) { _, _ in
                viewModel.sanitizeInputAmount()
                viewModel.updateConversion()
            }
            .onChange(of: viewModel.fromCurrency) { _, _ in viewModel.updateConversion() }
            .onChange(of: viewModel.toCurrency) { _, _ in viewModel.updateConversion() }
        }
    }
}

#Preview {
    ContentView()
}
