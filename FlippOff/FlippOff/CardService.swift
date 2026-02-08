//
//  CardService.swift
//  FlippOff
//
//  Created by Aryan Singh on 2/7/26.
//

import Foundation

enum CardService {
    static let url = URL(string: "https://script.google.com/macros/s/AKfycbxnRXCkMYlXq8WjQH9vH972XSLxAerGExRESbWatGf2sw1-xYDba_LpJSzDMzYBAeqK/exec")!

    static func fetchCards() async throws -> [Card] {
        let (data, _) = try await URLSession.shared.data(from: url)

        guard let json = try? JSONSerialization.jsonObject(with: data) else {
            let snippet = String(data: data.prefix(200), encoding: .utf8) ?? "Unable to decode as UTF-8"
            throw NSError(domain: "CardService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid JSON. Response starts with: \(snippet)"])
        }

        // Parse raw structure - handles mixed types from Google Sheets (numbers, nulls, strings)
        if let objArray = json as? [[String: Any]] {
            // Array of objects: [{"Word":"Hello","Definition":"Hi","Level":0}, ...]
            let cards = objArray.compactMap { obj -> Card? in
                let word = (obj["word"] ?? obj["Word"] ?? obj["term"]) as? String ?? ""
                let def = (obj["definition"] ?? obj["Definition"] ?? obj["meaning"]) as? String ?? ""
                guard !word.isEmpty else { return nil }
                let level: Int
                let levelVal = obj["level"] ?? obj["Level"]
                if let n = levelVal as? Int { level = n }
                else if let n = levelVal as? Double { level = Int(n) }
                else if let s = levelVal as? String { level = Int(s) ?? 0 }
                else { level = 0 }
                return Card(word: word, definition: def, level: level)
            }
            return cards.sorted { $0.level < $1.level }
        }

        let rows: [[Any]]
        if let arr = json as? [[Any]] {
            rows = arr
        } else if let obj = json as? [String: Any],
                  let v = obj["values"] as? [[Any]] {
            rows = v
        } else if let obj = json as? [String: Any],
                  let v = (obj["data"] ?? obj["rows"] ?? obj["cards"]) as? [[Any]] {
            rows = v
        } else {
            throw NSError(domain: "CardService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Unexpected JSON structure"])
        }

        let stringRows = rows.map { row in
            row.map { cell -> String in
                if cell is NSNull || (cell as? String)?.isEmpty == true { return "" }
                if let s = cell as? String { return s }
                if let n = cell as? Int { return String(n) }
                if let n = cell as? Double { return String(Int(n)) }
                return String(describing: cell)
            }
        }

        let dataRows = skipHeaderIfNeeded(stringRows)
        let cards = dataRows.compactMap { row -> Card? in
            guard row.count >= 2, !row[0].isEmpty else { return nil }
            let level = row.count >= 3 ? Int(row[2]) ?? 0 : 0
            return Card(word: row[0], definition: row[1], level: level)
        }

        return cards.sorted { $0.level < $1.level }
    }

    private static func skipHeaderIfNeeded(_ rows: [[String]]) -> [[String]] {
        guard let first = rows.first, first.count >= 1 else { return rows }
        let firstCell = first[0].lowercased()
        if firstCell == "word" || firstCell == "term" || firstCell == "front" {
            return Array(rows.dropFirst())
        }
        return rows
    }

    /// Syncs level update to Google Sheets via POST. Fire-and-forget.
    static func syncLevel(word: String, newLevel: Int) {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = ["word": word, "newLevel": newLevel]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        URLSession.shared.dataTask(with: request) { _, _, _ in }.resume()
    }
}
