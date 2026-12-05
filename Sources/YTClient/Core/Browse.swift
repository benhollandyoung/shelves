import Foundation

/// Languages you can browse native content in.
enum NativeLanguage: String, CaseIterable, Identifiable {
    case french, german, spanish, italian, portuguese, japanese, korean, russian

    var id: Self { self }

    /// ISO 639-1 code, sent to YouTube as the relevance language.
    var code: String {
        switch self {
        case .french: "fr"
        case .german: "de"
        case .spanish: "es"
        case .italian: "it"
        case .portuguese: "pt"
        case .japanese: "ja"
        case .korean: "ko"
        case .russian: "ru"
        }
    }

    /// The language's name, in English, for the dropdown.
    var name: String {
        switch self {
        case .french: "French"
        case .german: "German"
        case .spanish: "Spanish"
        case .italian: "Italian"
        case .portuguese: "Portuguese"
        case .japanese: "Japanese"
        case .korean: "Korean"
        case .russian: "Russian"
        }
    }
}

/// Kinds of content to browse. Each one is searched by its word in the chosen language.
enum ContentCategory: String, CaseIterable, Identifiable {
    case documentary, vlog, news, comedy, music, cooking, science

    var id: Self { self }

    var label: String {
        switch self {
        case .documentary: "Documentaries"
        case .vlog: "Vlogs"
        case .news: "News"
        case .comedy: "Comedy"
        case .music: "Music"
        case .cooking: "Cooking"
        case .science: "Science"
        }
    }

    /// The YouTube category that matches, where one exists, to narrow the results.
    var youTubeCategory: Category {
        switch self {
        case .documentary, .vlog: .any
        case .news: .any
        case .comedy: .comedy
        case .music: .music
        case .cooking: .howto
        case .science: .science
        }
    }

    /// The word to search for, in the language. Vlog is the same word in most languages.
    func term(in language: NativeLanguage) -> String {
        switch (self, language) {
        case (.documentary, .french): "documentaire"
        case (.documentary, .german): "Dokumentation"
        case (.documentary, .spanish): "documental"
        case (.documentary, .italian): "documentario"
        case (.documentary, .portuguese): "documentário"
        case (.documentary, .japanese): "ドキュメンタリー"
        case (.documentary, .korean): "다큐멘터리"
        case (.documentary, .russian): "документальный фильм"

        case (.vlog, .korean): "브이로그"
        case (.vlog, .russian): "влог"
        case (.vlog, .japanese): "Vlog"
        case (.vlog, _): "vlog"

        case (.news, .french): "actualités"
        case (.news, .german): "Nachrichten"
        case (.news, .spanish): "noticias"
        case (.news, .italian): "notizie"
        case (.news, .portuguese): "notícias"
        case (.news, .japanese): "ニュース"
        case (.news, .korean): "뉴스"
        case (.news, .russian): "новости"

        case (.comedy, .french): "humour"
        case (.comedy, .german): "Comedy"
        case (.comedy, .spanish): "humor"
        case (.comedy, .italian): "comicità"
        case (.comedy, .portuguese): "humor"
        case (.comedy, .japanese): "お笑い"
        case (.comedy, .korean): "코미디"
        case (.comedy, .russian): "юмор"

        case (.music, .french): "musique"
        case (.music, .german): "Musik"
        case (.music, .spanish): "música"
        case (.music, .italian): "musica"
        case (.music, .portuguese): "música"
        case (.music, .japanese): "音楽"
        case (.music, .korean): "음악"
        case (.music, .russian): "музыка"

        case (.cooking, .french): "cuisine"
        case (.cooking, .german): "Kochen"
        case (.cooking, .spanish): "cocina"
        case (.cooking, .italian): "cucina"
        case (.cooking, .portuguese): "culinária"
        case (.cooking, .japanese): "料理"
        case (.cooking, .korean): "요리"
        case (.cooking, .russian): "кулинария"

        case (.science, .french): "science"
        case (.science, .german): "Wissenschaft"
        case (.science, .spanish): "ciencia"
        case (.science, .italian): "scienza"
        case (.science, .portuguese): "ciência"
        case (.science, .japanese): "科学"
        case (.science, .korean): "과학"
        case (.science, .russian): "наука"
        }
    }
}
