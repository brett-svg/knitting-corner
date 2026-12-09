import Foundation
import SwiftUI

// Projects as the backend sends them (`GET /api/projects`, `GET /api/projects/:id`).
// See lib/data.ts `rowToProject`.

nonisolated enum ProjectStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case active = "Active"
    case planned = "Planned"
    case paused = "Paused"
    case completed = "Completed"

    var id: Self { self }

    var label: LocalizedStringKey {
        switch self {
        case .active: "On the Needles"
        case .planned: "Planned"
        case .paused: "Paused"
        case .completed: "Finished"
        }
    }

    var systemImage: String {
        switch self {
        case .active: "play.circle.fill"
        case .planned: "calendar"
        case .paused: "pause.circle.fill"
        case .completed: "checkmark.circle.fill"
        }
    }
}

nonisolated struct ProjectDTO: Codable, Equatable, Sendable, Identifiable {
    let id: String
    let name: String
    let status: ProjectStatus
    /// 0...1
    let progress: Double
    let yarnIds: [String]
    /// A CSS gradient, or (for projects with a photo) a file URL.
    let hero: String
    /// "YYYY-MM-DD"
    let updatedAt: String
    let recipient: String?
    /// "YYYY-MM-DD"
    let giftDate: String?
    /// "YYYY-MM-DD"
    let finishedAt: String?
    // Newer fields; optional so an older server still decodes.
    var patternId: String?
    var patternName: String?
    /// The pattern's required yards, for "is there enough?".
    var patternYardage: Int?
    var notes: String?
    var imageUrl: String?
    /// The row counter (absent from older servers).
    var rowCount: Int?
    /// The used yarn was already taken out of the stash (it can only happen once).
    var yarnUsed: Bool?

    /// Gradient colors for the hero (empty when the hero is a photo).
    var heroHexes: [String] { Swatch.hexes(fromCSS: hero) }

    var gift: Date? { giftDate.flatMap(DayFormat.localDate(from:)) }
    var finished: Date? { finishedAt.flatMap(DayFormat.localDate(from:)) }
}

nonisolated struct ProjectsResponse: Decodable, Sendable {
    let projects: [ProjectDTO]
}

nonisolated struct ProjectDetailResponse: Decodable, Sendable {
    let project: ProjectDTO
    let yarns: [YarnDTO]
}

/// What `POST /api/projects` takes.
nonisolated struct NewProject: Encodable, Equatable, Sendable {
    var name: String
    var status: ProjectStatus
    var patternId: String?
    var recipient: String?
    /// "YYYY-MM-DD"
    var giftDate: String?
    var notes: String?
    var yarnIds: [String] = []
    /// The phone's calendar day when created as Completed.
    var finishedOn: String?
}

/// Calendar days ("2026-12-05") as the server stores them. Read and written in UTC so a day
/// never shifts by one in another time zone.
nonisolated enum DayFormat {
    private static var style: Date.ISO8601FormatStyle {
        Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
    }

    static func date(from string: String) -> Date? {
        try? Date(String(string.prefix(10)), strategy: style)
    }

    /// Server days are Gregorian. Calendar.current may be Buddhist or Japanese (year 2569 or 8),
    /// so use a Gregorian calendar in the phone's time zone.
    private static var localGregorian: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    static func string(from date: Date) -> String {
        // The picker's date is local; keep its calendar day.
        let parts = localGregorian.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// For showing a stored day: the same calendar day at local noon.
    static func localDate(from string: String) -> Date? {
        guard let utc = date(from: string) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let parts = calendar.dateComponents([.year, .month, .day], from: utc)
        let local = DateComponents(year: parts.year, month: parts.month, day: parts.day, hour: 12)
        return localGregorian.date(from: local)
    }
}
