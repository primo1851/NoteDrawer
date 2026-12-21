import Foundation

/// Where the Moon and Sun stand along the ecliptic, for the moon sign on Home (KAN-130).
/// Dynamical time is taken as universal time (about 70 seconds apart), which moves the Moon
/// well under a minute of arc.
enum MoonPosition {
    /// The 20 largest terms of Meeus, Astronomical Algorithms, table 47.A:
    /// multiples of D, M, M′, F and the coefficient of the sine in millionths of a degree.
    private static let terms: [(d: Double, m: Double, mp: Double, f: Double, l: Double)] = [
        (0, 0, 1, 0, 6288774), (2, 0, -1, 0, 1274027), (2, 0, 0, 0, 658314), (0, 0, 2, 0, 213618),
        (0, 1, 0, 0, -185116), (0, 0, 0, 2, -114332), (2, 0, -2, 0, 58793), (2, -1, -1, 0, 57066),
        (2, 0, 1, 0, 53322), (2, -1, 0, 0, 45758), (0, 1, -1, 0, -40923), (1, 0, 0, 0, -34720),
        (0, 1, 1, 0, -30383), (2, 0, 0, -2, 15327), (0, 0, 1, 2, -12528), (0, 0, 1, -2, 10980),
        (4, 0, -1, 0, 10675), (0, 0, 3, 0, 10034), (4, 0, -2, 0, 8548), (2, 1, -1, 0, -7888),
    ]

    /// Julian centuries from J2000.0.
    static func centuries(_ date: Date) -> Double {
        let jd = date.timeIntervalSince1970 / 86_400 + 2440587.5
        return (jd - 2451545.0) / 36525
    }

    /// The Moon's geocentric ecliptic longitude in degrees, 0 ..< 360 (Meeus ch. 47; within
    /// about 0.3° with these terms).
    static func longitude(at date: Date) -> Double {
        let t = centuries(date)
        let t2 = t * t, t3 = t2 * t, t4 = t3 * t
        let lp = 218.3164477 + 481267.88123421 * t - 0.0015786 * t2 + t3 / 538841 - t4 / 65194000
        let d = 297.8501921 + 445267.1114034 * t - 0.0018819 * t2 + t3 / 545868 - t4 / 113065000
        let m = 357.5291092 + 35999.0502909 * t - 0.0001536 * t2 + t3 / 24490000
        let mp = 134.9633964 + 477198.8675055 * t + 0.0087414 * t2 + t3 / 69699 - t4 / 14712000
        let f = 93.2720950 + 483202.0175233 * t - 0.0036539 * t2 - t3 / 3526000 + t4 / 863310000
        let a1 = 119.75 + 131.849 * t
        let a2 = 53.09 + 479264.290 * t
        let e = 1 - 0.002516 * t - 0.0000074 * t2
        var sum = 0.0
        for term in terms {
            let angle = term.d * d + term.m * m + term.mp * mp + term.f * f
            let factor = abs(term.m) == 1 ? e : (abs(term.m) == 2 ? e * e : 1)
            sum += term.l * factor * sin(radians(angle))
        }
        sum += 3958 * sin(radians(a1)) + 1962 * sin(radians(lp - f)) + 318 * sin(radians(a2))
        return normalized(lp + sum / 1_000_000)
    }

    static func radians(_ degrees: Double) -> Double { degrees.truncatingRemainder(dividingBy: 360) * .pi / 180 }

    static func normalized(_ degrees: Double) -> Double {
        let r = degrees.truncatingRemainder(dividingBy: 360)
        return r < 0 ? r + 360 : r
    }
}

enum SunPosition {
    /// The Sun's apparent longitude in degrees, 0 ..< 360 (Meeus ch. 25, low accuracy: about 0.01°).
    static func longitude(at date: Date) -> Double {
        let t = MoonPosition.centuries(date)
        let l0 = 280.46646 + 36000.76983 * t + 0.0003032 * t * t
        let m = MoonPosition.radians(357.52911 + 35999.05029 * t - 0.0001537 * t * t)
        let c = (1.914602 - 0.004817 * t - 0.000014 * t * t) * sin(m)
            + (0.019993 - 0.000101 * t) * sin(2 * m) + 0.000289 * sin(3 * m)
        let omega = MoonPosition.radians(125.04 - 1934.136 * t)
        return MoonPosition.normalized(l0 + c - 0.00569 - 0.00478 * sin(omega))
    }
}
