import Foundation

/// How a yarn is named everywhere, matching the website: the colorway leads ("Azul Profundo"),
/// with brand and yarn underneath ("Malabrigo · Rios"). Colorways tell skeins apart; many
/// skeins share a brand and yarn.
nonisolated struct YarnName: Equatable, Sendable {
    let brand: String
    let productLine: String
    let colorway: String

    /// "Malabrigo · Rios", or whichever part exists.
    var maker: String {
        [brand, productLine].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The big line: the colorway, or brand and yarn when there's no colorway.
    var headline: String {
        if !colorway.isEmpty { return colorway }
        return maker.isEmpty ? String(localized: "Unnamed yarn") : maker
    }

    /// The line under the headline; empty when the headline already shows brand and yarn.
    var subtitle: String { colorway.isEmpty ? "" : maker }

    /// For VoiceOver and confirmations: "Azul Profundo, Malabrigo Rios".
    var spoken: String {
        let makerSpoken = [brand, productLine].filter { !$0.isEmpty }.joined(separator: " ")
        return [headline, colorway.isEmpty ? "" : makerSpoken].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

extension StashYarn {
    var name: YarnName { YarnName(brand: brand, productLine: productLine, colorway: colorway) }
}

extension YarnDTO {
    nonisolated var name: YarnName { YarnName(brand: brand, productLine: productLine, colorway: colorway) }
}

extension BinDTO.Yarn {
    nonisolated var name: YarnName { YarnName(brand: brand, productLine: productLine, colorway: colorway) }
}
