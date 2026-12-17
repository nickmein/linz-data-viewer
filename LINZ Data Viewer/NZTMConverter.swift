import Foundation

/// A coordinate in New Zealand Transverse Mercator 2000 (NZTM2000, EPSG:2193).
struct NZTMCoordinate: Equatable, Sendable {
    let easting: Double
    let northing: Double

    /// Formatted easting rounded to whole metres (e.g. "1,748,796 mE").
    var formattedEasting: String {
        "\(Self.wholeMetreFormatter.string(from: NSNumber(value: easting)) ?? "\(Int(easting.rounded()))") mE"
    }

    /// Formatted northing rounded to whole metres (e.g. "5,428,815 mN").
    var formattedNorthing: String {
        "\(Self.wholeMetreFormatter.string(from: NSNumber(value: northing)) ?? "\(Int(northing.rounded()))") mN"
    }

    /// Formatted easting and northing pair for clipboard export.
    var copyableString: String {
        String(format: "%.2f, %.2f", easting, northing)
    }

    private static let wholeMetreFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        formatter.minimumFractionDigits = 0
        return formatter
    }()
}

/// Converts geographic coordinates (NZGD2000 / WGS84) to NZTM2000 (EPSG:2193)
/// using the official LINZS25002 Transverse Mercator projection series.
enum NZTMConverter {
    // GRS80 ellipsoid parameters (used by NZGD2000, practically coincident with WGS84 at metre accuracy)
    private nonisolated static let semiMajorAxis = 6_378_137.0
    private nonisolated static let inverseFlattening = 298.257222101
    private nonisolated static let flattening = 1.0 / inverseFlattening
    private nonisolated static let eccentricitySquared = 2.0 * flattening - flattening * flattening

    // NZTM2000 projection constants
    private nonisolated static let centralMeridianRadians = 173.0 * .pi / 180.0
    private nonisolated static let scaleFactor = 0.9996
    private nonisolated static let falseEasting = 1_600_000.0
    private nonisolated static let falseNorthing = 10_000_000.0

    /// Converts latitude and longitude in decimal degrees to an NZTM2000 coordinate.
    nonisolated static func fromGeographic(latitude: Double, longitude: Double) -> NZTMCoordinate {
        let phi = latitude * .pi / 180.0
        let lambda = longitude * .pi / 180.0

        let sinPhi = sin(phi)
        let cosPhi = cos(phi)
        let tanPhi = tan(phi)
        let t2 = tanPhi * tanPhi
        let t4 = t2 * t2
        let t6 = t4 * t2

        let e2 = eccentricitySquared
        let e4 = e2 * e2
        let e6 = e4 * e2

        let oneMinusE2Sin2 = 1.0 - e2 * sinPhi * sinPhi
        let nu = semiMajorAxis / sqrt(oneMinusE2Sin2)
        let rho = semiMajorAxis * (1.0 - e2) / pow(oneMinusE2Sin2, 1.5)
        let psi = nu / rho
        let psi2 = psi * psi
        let psi3 = psi2 * psi
        let psi4 = psi3 * psi

        // Meridian arc distance from the equator (origin latitude = 0)
        let a0 = 1.0 - e2 / 4.0 - 3.0 * e4 / 64.0 - 5.0 * e6 / 256.0
        let a2 = (3.0 / 8.0) * (e2 + e4 / 4.0 + 15.0 * e6 / 128.0)
        let a4 = (15.0 / 256.0) * (e4 + 3.0 * e6 / 4.0)
        let a6 = 35.0 * e6 / 3072.0
        let meridianDistance = semiMajorAxis * (
            a0 * phi
            - a2 * sin(2.0 * phi)
            + a4 * sin(4.0 * phi)
            - a6 * sin(6.0 * phi)
        )

        // Wrap longitude difference into [-pi, pi]
        var omega = lambda - centralMeridianRadians
        while omega > .pi { omega -= 2.0 * .pi }
        while omega < -.pi { omega += 2.0 * .pi }

        let omega2 = omega * omega
        let cos2 = cosPhi * cosPhi

        // Easting expansion (Krüger / Redfearn up to 7th order in omega)
        let eastingTerm1 = omega * cosPhi
        let eastingTerm3 = (omega * omega2 * cosPhi * cos2 / 6.0) * (psi - t2)
        let eastingTerm5 = (pow(omega, 5) * pow(cosPhi, 5) / 120.0) * (
            4.0 * psi3 * (1.0 - 6.0 * t2)
            + psi2 * (1.0 + 8.0 * t2)
            - 2.0 * psi * t2
            + t4
        )
        let eastingTerm7 = (pow(omega, 7) * pow(cosPhi, 7) / 5040.0) * (
            61.0 - 479.0 * t2 + 179.0 * t4 - t6
        )
        let easting = falseEasting + scaleFactor * nu * (
            eastingTerm1 + eastingTerm3 + eastingTerm5 + eastingTerm7
        )

        // Northing expansion (Krüger / Redfearn up to 8th order in omega)
        let northingTerm2 = (omega2 / 2.0) * nu * sinPhi * cosPhi
        let northingTerm4 = (pow(omega, 4) / 24.0) * nu * sinPhi * pow(cosPhi, 3) * (
            4.0 * psi2 + psi - t2
        )
        let northingTerm6 = (pow(omega, 6) / 720.0) * nu * sinPhi * pow(cosPhi, 5) * (
            8.0 * psi4 * (11.0 - 24.0 * t2)
            - 28.0 * psi3 * (1.0 - 6.0 * t2)
            + psi2 * (1.0 - 32.0 * t2)
            - 2.0 * psi * t2
            + t4
        )
        let northingTerm8 = (pow(omega, 8) / 40320.0) * nu * sinPhi * pow(cosPhi, 7) * (
            1385.0 - 3111.0 * t2 + 543.0 * t4 - t6
        )
        let northing = falseNorthing + scaleFactor * (
            meridianDistance + northingTerm2 + northingTerm4 + northingTerm6 + northingTerm8
        )

        return NZTMCoordinate(easting: easting, northing: northing)
    }
}
