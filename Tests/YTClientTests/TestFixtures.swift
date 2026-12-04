import Foundation
@testable import YTClient

/// Fixed interests for tests, so assertions don't depend on the app's defaults.
enum TestInterests {
    static let profile = InterestProfile(interests: [
        Interest(id: "german", label: "German", keywords: ["german", "deutsch", "comprehensible input"],
                 weight: 1.0, starterQuery: "German comprehensible input"),
        Interest(id: "maths", label: "Mathematics", keywords: ["maths", "mathematics", "math", "calculus", "linear algebra", "probability", "proof"],
                 weight: 0.9, starterQuery: "interesting maths lectures"),
        Interest(id: "stats-ml", label: "Statistics & ML", keywords: ["statistics", "machine learning", "wavelet", "wavelets", "signal processing", "fourier", "neural network"],
                 weight: 0.8, starterQuery: "wavelets signal processing lecture"),
        Interest(id: "swift", label: "Swift & Apple dev", keywords: ["swift", "swiftui", "xcode"],
                 weight: 0.7, starterQuery: "SwiftUI tutorial"),
        Interest(id: "wodehouse", label: "Wodehouse & audiobooks", keywords: ["wodehouse", "audiobook"],
                 weight: 0.7, starterQuery: "P. G. Wodehouse audiobook"),
        Interest(id: "typesetting", label: "LaTeX & TikZ", keywords: ["latex", "tikz"],
                 weight: 0.5, starterQuery: "TikZ tutorial"),
        Interest(id: "teaching", label: "Tutoring", keywords: ["tutoring", "tutor"],
                 weight: 0.5, starterQuery: "how to teach maths"),
        Interest(id: "memory", label: "Spaced repetition", keywords: ["anki", "flashcard", "spaced repetition"],
                 weight: 0.4, starterQuery: "spaced repetition explained"),
        Interest(id: "design", label: "Interface design", keywords: ["ui design", "typography", "apple design"],
                 weight: 0.4, starterQuery: "typography in interface design"),
    ])
}
