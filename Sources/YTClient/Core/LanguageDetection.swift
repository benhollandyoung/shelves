import Foundation
import NaturalLanguage

/// Works out which language a piece of text is in, on this Mac. Nothing is sent anywhere.
enum LanguageDetector {
    /// The language's English name, such as "French", or nil when the text is too short or unclear.
    static func detect(_ text: String) -> String? {
        let letters = text.filter(\.isLetter)
        guard letters.count >= 20 else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let language = recognizer.dominantLanguage, language != .undetermined else { return nil }
        return Locale(identifier: "en").localizedString(forLanguageCode: language.rawValue)
    }
}
