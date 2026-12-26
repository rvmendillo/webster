import Foundation

// Numbers and dates as the app writes them. The app is in English, whatever the language of the device.
private let english = Locale(identifier: "en_US")

/// "31,400".
public func number(_ x: Int) -> String { x.formatted(IntegerFormatStyle<Int>(locale: english)) }

/// "1 word", "2 words", "1,200 families".
public func count(_ n: Int, _ thing: String) -> String {
    let plural = thing.hasSuffix("y") && !thing.hasSuffix("day") ? thing.dropLast() + "ies" : thing + "s"
    return "\(number(n)) \(n == 1 ? thing : String(plural))"
}

/// "54%". Never 0% or 100% when it is not exactly that.
public func percent(_ share: Double) -> String {
    let rounded = Int((share * 100).rounded())
    if rounded == 0, share > 0 { return "less than 1%" }
    if rounded == 100, share < 1 { return "more than 99%" }
    return "\(rounded)%"
}

/// A count that is an estimate: rounded so that it does not look exact. 31,412 gives 31,400.
public func about(_ x: Double) -> Int {
    let step = x >= 1000 ? 100.0 : x >= 100 ? 10 : 1
    return Int((x / step).rounded() * step)
}
