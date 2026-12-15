import Foundation

/// Works out a daily goal from body weight, activity and heat. A common rule of thumb
/// is about 33 ml per kg, plus extra for exercise and hot days. It's a starting
/// point, not medical advice.
enum GoalCalculator {
    static let mlPerKg = 33
    static let hotWeatherExtraML = 500
    static let range = 1000...6000
    static let kgPerPound = 0.45359237

    static func goal(weightKg: Int, activity: ActivityLevel, hotWeather: Bool) -> Int {
        let base = max(0, weightKg) * mlPerKg
        let total = base + activity.extraML + (hotWeather ? hotWeatherExtraML : 0)
        let rounded = Int((Double(total) / 50).rounded()) * 50
        return min(max(rounded, range.lowerBound), range.upperBound)
    }

    static func pounds(fromKg kg: Int) -> Int { Int((Double(kg) / kgPerPound).rounded()) }
    static func kg(fromPounds lb: Int) -> Int { Int((Double(lb) * kgPerPound).rounded()) }
}
