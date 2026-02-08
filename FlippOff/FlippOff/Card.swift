//
//  Card.swift
//  FlippOff
//
//  Created by Aryan Singh on 2/7/26.
//

import Foundation

struct Card: Codable, Identifiable {
    let word: String
    let definition: String
    let level: Int

    var id: String { word + definition }

    init(word: String, definition: String, level: Int = 0) {
        self.word = word
        self.definition = definition
        self.level = level
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: FlexibleCodingKeys.self)
        // Support: word, term, front
        word = (try? container.decode(String.self, forKey: .word))
            ?? (try? container.decode(String.self, forKey: .term))
            ?? (try? container.decode(String.self, forKey: .front))
            ?? ""
        // Support: definition, meaning, back, def
        definition = (try? container.decode(String.self, forKey: .definition))
            ?? (try? container.decode(String.self, forKey: .meaning))
            ?? (try? container.decode(String.self, forKey: .back))
            ?? (try? container.decode(String.self, forKey: .def))
            ?? ""
        // Support: level as Int or String
        if let l = try? container.decodeIfPresent(Int.self, forKey: .level) {
            level = l
        } else if let s = try? container.decodeIfPresent(String.self, forKey: .level), let l = Int(s) {
            level = l
        } else {
            level = 0
        }
    }

    private enum FlexibleCodingKeys: String, CodingKey {
        case word, term, front, definition, meaning, back, def, level
    }
}
