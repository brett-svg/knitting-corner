import Foundation
import SwiftData

enum StashGrouping: String, CaseIterable, Identifiable {
    case none, weight, location
    var id: Self { self }

    var label: LocalizedStringResource {
        switch self {
        case .none: "None"
        case .weight: "Weight"
        case .location: "Storage Bin"
        }
    }

    var sectionKey: KeyPath<StashYarn, String> {
        switch self {
        case .none: \.noSection
        case .weight: \.weightSection
        case .location: \.locationSection
        }
    }
}

enum StashSort: String, CaseIterable, Identifiable {
    case recent, brand, colorway, yardage
    var id: Self { self }

    var label: LocalizedStringResource {
        switch self {
        case .recent: "Recently Added"
        case .brand: "Brand"
        case .colorway: "Colorway"
        case .yardage: "Most Yardage"
        }
    }
}

enum StashAvailability: String, CaseIterable, Identifiable {
    case all, available, reserved
    var id: Self { self }

    var label: LocalizedStringResource {
        switch self {
        case .all: "All Yarn"
        case .available: "Available"
        case .reserved: "Reserved for Projects"
        }
    }
}

enum StashLayout: String { case grid, palette }

/// Everything that decides which yarns show and in what order.
struct StashFilter: Equatable {
    var search = ""
    var weight: YarnWeight?
    var availability = StashAvailability.all
    var sort = StashSort.recent
    var grouping = StashGrouping.none

    var isFiltering: Bool {
        !search.trimmingCharacters(in: .whitespaces).isEmpty || weight != nil || availability != .all
    }

    var predicate: Predicate<StashYarn> {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        let anyText = query.isEmpty
        let weightName = weight?.rawValue ?? ""
        let anyWeight = weight == nil
        let onlyAvailable = availability == .available
        let onlyReserved = availability == .reserved
        return #Predicate<StashYarn> { yarn in
            (anyText || yarn.searchText.localizedStandardContains(query))
                && (anyWeight || yarn.weight == weightName)
                && (!onlyAvailable || !yarn.reserved)
                && (!onlyReserved || yarn.reserved)
        }
    }

    /// The grouping key sorts first so each section's yarns sit together.
    var sortDescriptors: [SortDescriptor<StashYarn>] {
        var descriptors: [SortDescriptor<StashYarn>] = switch grouping {
        case .none: []
        case .weight: [SortDescriptor(\.weightSection)]
        case .location: [SortDescriptor(\.locationSection)]
        }
        switch sort {
        case .recent: descriptors.append(SortDescriptor(\.addedAt, order: .reverse))
        case .brand: descriptors += [SortDescriptor(\.brand), SortDescriptor(\.productLine)]
        case .colorway: descriptors.append(SortDescriptor(\.colorway))
        case .yardage: descriptors.append(SortDescriptor(\.totalYardage, order: .reverse))
        }
        return descriptors
    }
}
