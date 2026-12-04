import Foundation

/// A chapter named in a pasted transcript, with the time its first timed line starts.
struct Chapter: Equatable {
    var title: String
    var start: Int
}

/// Finds chapters in a transcript. A chapter is an untimed heading such as "Chapter 1: Début" (or "Chapitre 2 - …").
/// Its start is the first timed line after the heading and before the next heading. A heading with no timed
/// line in that span is skipped, since there is nowhere to jump to.
func transcriptChapters(in lines: [TranscriptLine]) -> [Chapter] {
    let heading = try! Regex(#"(?i)^(?:chapter|chapitre)\s+\d+\s*[:.\-–—]\s*\S.*$"#)

    func isHeading(_ line: TranscriptLine) -> Bool {
        line.start == nil && line.text.wholeMatch(of: heading) != nil
    }

    var chapters: [Chapter] = []
    for (index, line) in lines.enumerated() where isHeading(line) {
        var start: Int?
        for next in lines[(index + 1)...] {
            if isHeading(next) { break }
            if let timed = next.start {
                start = timed
                break
            }
        }
        if let start {
            chapters.append(Chapter(title: line.text.trimmingCharacters(in: .whitespaces), start: start))
        }
    }
    return chapters
}
