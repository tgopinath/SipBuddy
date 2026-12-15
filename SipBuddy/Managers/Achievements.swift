import Foundation

/// A badge and how close you are to it.
struct Achievement: Identifiable, Equatable {
    let id: String
    let emoji: String
    let title: String
    let detail: String
    /// 0…1. Earned at 1.
    let progress: Double
    var isEarned: Bool { progress >= 1 }
}

/// Pure badge rules over the log. Nothing is stored: badges are worked out from
/// history, so they survive restores and edits.
enum Achievements {
    static func evaluate(_ entries: [WaterEntry], goal: Int, now: Date = Date(),
                         calendar: Calendar = .current) -> [Achievement] {
        let totals = StatisticsManager.dailyTotals(entries, calendar: calendar)
        let lifetime = totals.values.reduce(0, +)
        let goalDays = goal > 0 ? totals.values.filter { $0 >= goal }.count : 0
        let longest = StatisticsManager.longestStreak(totals: totals, goal: goal, calendar: calendar)
        let bestRatio = goal > 0 ? Double(totals.values.max() ?? 0) / Double(goal) : 0
        let kinds = Set(entries.map(\.drink)).count
        let early = entries.contains { $0.date.minutesOfDay(calendar) < 8 * 60 }

        func ratio(_ value: Int, _ target: Int) -> Double { min(1, Double(value) / Double(target)) }

        return [
            Achievement(id: "firstSip", emoji: "🌱", title: "First sip",
                        detail: "Log your first drink.", progress: entries.isEmpty ? 0 : 1),
            Achievement(id: "firstGoal", emoji: "🎯", title: "Goal getter",
                        detail: "Reach your daily goal.", progress: ratio(goalDays, 1)),
            Achievement(id: "streak3", emoji: "🔥", title: "On a roll",
                        detail: "Meet your goal 3 days in a row.", progress: ratio(longest, 3)),
            Achievement(id: "streak7", emoji: "📅", title: "Full week",
                        detail: "Meet your goal 7 days in a row.", progress: ratio(longest, 7)),
            Achievement(id: "streak30", emoji: "🏆", title: "Habit made",
                        detail: "Meet your goal 30 days in a row.", progress: ratio(longest, 30)),
            Achievement(id: "goalDays10", emoji: "⭐️", title: "Ten good days",
                        detail: "Meet your goal on 10 days.", progress: ratio(goalDays, 10)),
            Achievement(id: "goalDays50", emoji: "🌟", title: "Fifty good days",
                        detail: "Meet your goal on 50 days.", progress: ratio(goalDays, 50)),
            Achievement(id: "litres10", emoji: "🪣", title: "10 litres",
                        detail: "Drink 10 L in total.", progress: ratio(lifetime, 10_000)),
            Achievement(id: "litres100", emoji: "🛁", title: "100 litres",
                        detail: "Drink 100 L in total.", progress: ratio(lifetime, 100_000)),
            Achievement(id: "overachiever", emoji: "🚀", title: "Extra mile",
                        detail: "Reach 150% of your goal in a day.", progress: min(1, bestRatio / 1.5)),
            Achievement(id: "earlyBird", emoji: "🐦", title: "Early bird",
                        detail: "Have a drink before 8 am.", progress: early ? 1 : 0),
            Achievement(id: "variety", emoji: "🍹", title: "Mix it up",
                        detail: "Log 4 kinds of drink.", progress: ratio(kinds, 4)),
        ]
    }

    static func earnedIDs(_ entries: [WaterEntry], goal: Int, calendar: Calendar = .current) -> Set<String> {
        Set(evaluate(entries, goal: goal, calendar: calendar).filter(\.isEarned).map(\.id))
    }
}

/// Today's plant grows with your progress towards the goal.
enum PlantStage: Int, CaseIterable, Comparable {
    case seed, sprout, seedling, growing, budding, blooming

    init(progress: Double) {
        switch progress {
        case ..<0.001: self = .seed
        case ..<0.25: self = .sprout
        case ..<0.5: self = .seedling
        case ..<0.75: self = .growing
        case ..<1: self = .budding
        default: self = .blooming
        }
    }

    static func < (a: PlantStage, b: PlantStage) -> Bool { a.rawValue < b.rawValue }

    var title: String {
        switch self {
        case .seed: return "A seed"
        case .sprout: return "Sprouting"
        case .seedling: return "A seedling"
        case .growing: return "Growing well"
        case .budding: return "Budding"
        case .blooming: return "In bloom"
        }
    }

    var caption: String {
        switch self {
        case .seed: return "Your first drink today plants it."
        case .sprout: return "It's waking up. Keep sipping."
        case .seedling: return "A quarter of the way there."
        case .growing: return "Halfway. Looking good."
        case .budding: return "Nearly there. One more glass?"
        case .blooming: return "Goal reached. It's flowering!"
        }
    }
}
