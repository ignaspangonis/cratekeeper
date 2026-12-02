import Foundation

public enum FuzzyMatch {
    public static func score(_ candidate: String, query: String) -> Int? {
        let query = query.lowercased().filter { !$0.isWhitespace }
        guard !query.isEmpty else { return 0 }
        let text = Array(candidate.lowercased())
        var score = 0
        var position = 0
        var previous = -2
        for character in query {
            guard let found = text[position...].firstIndex(of: character) else { return nil }
            score += found == previous + 1 ? 5 : 1
            if found == 0 || text[found - 1] == "/" || text[found - 1] == " " { score += 3 }
            previous = found
            position = found + 1
        }
        return score * 100 - candidate.count
    }

    public static func rank(_ candidates: [String], query: String) -> [String] {
        candidates
            .compactMap { candidate in score(candidate, query: query).map { (candidate, $0) } }
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
            .map(\.0)
    }
}
