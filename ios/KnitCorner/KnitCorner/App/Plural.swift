import Foundation

/// Counted nouns with correct plurals ("1 skein", "3 skeins") via Foundation's automatic
/// grammar agreement, so they stay right when the app is translated.
enum Plural {
    static func skeins(_ count: Int) -> String {
        String(AttributedString(localized: "^[\(count) skein](inflect: true)").characters)
    }

    static func yarns(_ count: Int) -> String {
        String(AttributedString(localized: "^[\(count) yarn](inflect: true)").characters)
    }

    static func projects(_ count: Int) -> String {
        String(AttributedString(localized: "^[\(count) project](inflect: true)").characters)
    }
}
