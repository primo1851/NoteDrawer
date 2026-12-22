import Foundation

/// How a page might look years from now (KAN-149): the paper warms, and each historical ink turns
/// in the way conservators describe. It is only a way of looking at a page. The sources, and what
/// they do not say, are in Documentation/Engineering/ADR/014.md.
enum PageAge {
    /// The ages whose colors are set, in years. Any age between is a mix of the two around it, so
    /// two pictures of the page, one over the other, show every age exactly.
    static let stops: [Double] = [0, 1, 50, 150, 300]

    static func valid(_ years: Double) -> Double { years.isFinite ? min(stops.last!, max(0, years)) : 0 }

    /// The stop at or before an age, and how far on it is to the next, from 0 to 1.
    static func mix(_ years: Double) -> (stop: Int, share: Double) {
        let years = valid(years)
        let stop = min(stops.count - 2, (stops.lastIndex { $0 <= years } ?? 0))
        return (stop, (years - stops[stop]) / (stops[stop + 1] - stops[stop]))
    }

    /// Where an age sits on a slider from 0 to 1, with the stops evenly spaced.
    static func position(_ years: Double) -> Double {
        let mix = mix(years)
        return (Double(mix.stop) + mix.share) / Double(stops.count - 1)
    }
    static func years(at position: Double) -> Double {
        let along = (position.isFinite ? min(1, max(0, position)) : 0) * Double(stops.count - 1)
        let stop = min(stops.count - 2, Int(along))
        return stops[stop] + (stops[stop + 1] - stops[stop]) * (along - Double(stop))
    }

    static func name(_ years: Double) -> String {
        let years = valid(years)
        if years == 0 { return "Now" }
        if years < 0.95 { return "Within a year" }
        let whole = Int(years.rounded())
        return whole == 1 ? "1 year" : "\(whole) years"
    }

    /// How much red, green and blue light the paper still gives back at each stop: it yellows,
    /// then browns.
    static let paper: [[Double]] = [[1, 1, 1], [0.998, 0.995, 0.985], [0.97, 0.94, 0.86], [0.935, 0.875, 0.74], [0.89, 0.80, 0.62]]

    static func blend(_ from: [Double], _ to: [Double], _ share: Double) -> [Double] {
        zip(from, to).map { $0 + ($1 - $0) * share }
    }
}

extension ManuscriptInk {
    /// The ink's color at each of `PageAge.stops`. Inks the sources call stable keep theirs.
    var agedHex: [String] {
        switch self {
        // Black at first, then brown as the iron and the paper oxidize.
        case .ironGall: return [hex, hex, "34292B", "4A3528", "5E4029"]
        // Soot does not change.
        case .carbon: return [hex, hex, hex, hex, hex]
        // Sources differ on sepia; it is shown barely paler.
        case .sepia: return [hex, hex, "5F442D", "63472F", "684B33"]
        case .oakGall: return [hex, hex, "6C4B2E", "6D4C2F", "6F4E30"]
        // Vermilion can blacken, in some places and not in others; it is shown darker overall.
        case .vermilion: return [hex, hex, "B03824", "9A3325", "842E25"]
        // Red lead turns toward black lead oxide.
        case .redLead: return [hex, "CE5E3A", "A84D33", "84402D", "663629"]
        case .ultramarine: return [hex, hex, hex, hex, hex]
        // Copper green browns.
        case .verdigris: return [hex, "408C74", "4F8061", "5E6E4A", "675736"]
        // Orpiment breaks down in light to a white oxide.
        case .orpiment: return [hex, "DAAC43", "DDB866", "E0C483", "E3CF9C"]
        case .tyrian: return [hex, hex, hex, hex, hex]
        }
    }
    static let agedColors: [ManuscriptInk: [[Double]]] = Dictionary(uniqueKeysWithValues: allCases.map { ink in
        (ink, ink.agedHex.map { text in
            let n = Int(text, radix: 16) ?? 0
            return [16, 8, 0].map { Double((n >> $0) & 255) / 255 }
        })
    })
}
