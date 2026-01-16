//
//  ExchangeRateService.swift
//  gos
//
//  Created by Никита Косянков on 16.01.2026.
//

import Foundation

struct ExchangeRatesResponse: Codable {
    let base: String
    let date: String
    let rates: [String: Double]
}

final class ExchangeRateService {
    private let ratesFile = "rates.json"
    private let latestURL = URL(string: "https://api.exchangerate-api.com/v4/latest/USD")

    func fetchLatestUSD() async throws -> ExchangeRatesResponse {
        guard let url = latestURL else {
            throw URLError(.badURL)
        }

        let (data, _) = try await URLSession.shared.data(from: url)
        try cacheRatesData(data)
        return try JSONDecoder().decode(ExchangeRatesResponse.self, from: data)
    }

    func loadCachedRates() -> ExchangeRatesResponse? {
        let url = documentsURL(fileName: ratesFile)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(ExchangeRatesResponse.self, from: data)
    }

    private func cacheRatesData(_ data: Data) throws {
        let url = documentsURL(fileName: ratesFile)
        try data.write(to: url, options: [.atomic])
    }

    private func documentsURL(fileName: String) -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(fileName)
    }
}
