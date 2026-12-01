import Foundation
import Testing
@testable import AnatomyCore

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let day: TimeInterval = 86_400

@Suite("SM-2")
struct SM2Tests {
    @Test func newCardIntervals() {
        let new = CardSchedule(due: t0)
        #expect(SM2.review(new, rating: .good, at: t0).intervalDays == 1)
        #expect(SM2.review(new, rating: .hard, at: t0).intervalDays == 1)
        #expect(SM2.review(new, rating: .easy, at: t0).intervalDays == 4)
        let again = SM2.review(new, rating: .again, at: t0)
        #expect(again.due == t0 + 60)
        #expect(again.lapses == 0, "eine neue Karte gilt nicht als vergessen")
        #expect(abs(again.easeFactor - 2.3) < 1e-9)
    }

    @Test func goodSeriesGrowsWithEase() {
        var schedule = CardSchedule(due: t0)
        var now = t0
        var intervals: [Double] = []
        for _ in 0..<4 {
            schedule = SM2.review(schedule, rating: .good, at: now)
            intervals.append(schedule.intervalDays)
            now = schedule.due
        }
        #expect(intervals == [1, 6, 15, 38])
        #expect(schedule.easeFactor == 2.5)
        #expect(schedule.repetitions == 4)
    }

    @Test func easeChangesAndFloor() {
        var schedule = CardSchedule(due: t0)
        schedule = SM2.review(schedule, rating: .easy, at: t0)
        #expect(abs(schedule.easeFactor - 2.6) < 1e-9)
        schedule = SM2.review(schedule, rating: .hard, at: t0)
        #expect(abs(schedule.easeFactor - 2.46) < 1e-9)
        for _ in 0..<20 { schedule = SM2.review(schedule, rating: .again, at: t0) }
        #expect(schedule.easeFactor == SM2.minimumEase)
    }

    @Test func lapseResetsLearnedCard() {
        var schedule = SM2.review(CardSchedule(due: t0), rating: .good, at: t0)
        schedule = SM2.review(schedule, rating: .good, at: t0 + day)
        let lapsed = SM2.review(schedule, rating: .again, at: t0 + 7 * day)
        #expect(lapsed.lapses == 1)
        #expect(lapsed.repetitions == 0)
        #expect(SM2.review(lapsed, rating: .good, at: t0 + 7 * day).intervalDays == 1)
    }

    @Test func intervalTexts() {
        let new = CardSchedule(due: t0)
        #expect(SM2.nextIntervalText(new, rating: .again, at: t0) == "1 Min")
        #expect(SM2.nextIntervalText(new, rating: .easy, at: t0) == "4 T")
        var old = CardSchedule(due: t0)
        old.repetitions = 5
        old.intervalDays = 100
        old.lastReview = t0
        #expect(SM2.nextIntervalText(old, rating: .good, at: t0) == "8 Mon")
    }
}

@Suite("Deck")
struct DeckTests {
    @Test func learningAddsThreeCardsOnce() {
        var deck = Deck()
        let first = deck.learn("delta", at: t0)
        let second = deck.learn("delta", at: t0 + 10)
        #expect(first.count == 3)
        #expect(second.isEmpty)
        #expect(deck.cards.map(\.id) == ["delta#A", "delta#B", "delta#C"])
        #expect(deck.isLearned("delta"))
        #expect(deck.dueCount(at: t0) == 3)
    }

    @Test func sessionOrderAndLimits() {
        var deck = Deck()
        deck.learn("a", at: t0)
        deck.learn("b", at: t0)
        var due = deck.card(id: "a#A")!
        due.schedule = SM2.review(due.schedule, rating: .good, at: t0 - 2 * day)
        deck.update(due)
        var later = deck.card(id: "a#B")!
        later.schedule = SM2.review(later.schedule, rating: .easy, at: t0)
        deck.update(later)
        let session = deck.sessionCards(at: t0, newLimit: 2)
        #expect(session.map(\.id) == ["a#A", "a#C", "b#A"])
        #expect(deck.sessionCards(at: t0, newLimit: 10, muscleIDs: ["b"]).map(\.muscleID) == ["b", "b", "b"])
        #expect(deck.dueCount(at: t0) == 5)
    }

    @Test func roundTripsAsJSON() throws {
        var deck = Deck()
        deck.learn("delta", at: t0)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        #expect(try decoder.decode(Deck.self, from: encoder.encode(deck)) == deck)
    }
}

private func card(_ muscle: String, _ type: CardType) -> Card {
    Card(muscleID: muscle, type: type, schedule: CardSchedule(due: t0))
}

@Suite("Abfrage-Sitzung")
struct QuizSessionTests {
    @Test func questionRevealRate() throws {
        var session = QuizSession(cards: [card("delta", .name), card("trapez", .details)])
        #expect(session.phase == .question)
        let early = session.rate(.good, at: t0)
        #expect(early == nil, "erst aufdecken")
        session.reveal(chosenMuscle: nil)
        let ratedCard = session.rate(.good, at: t0)
        let rated = try #require(ratedCard)
        #expect(rated.schedule.intervalDays == 1)
        #expect(session.current?.muscleID == "trapez")
        session.reveal(chosenMuscle: nil)
        _ = session.rate(.easy, at: t0)
        #expect(session.phase == .finished)
        #expect(session.reviewed == 2)
    }

    @Test func findCardSuggestsRating() {
        var session = QuizSession(cards: [card("delta", .find), card("trapez", .find)])
        session.reveal(chosenMuscle: "delta")
        #expect(session.phase == .answer(chosenMuscle: "delta", suggested: .good))
        #expect(session.defaultRating == .good)
        _ = session.rate(session.defaultRating, at: t0)
        session.reveal(chosenMuscle: "delta")
        #expect(session.defaultRating == .again)
        #expect(session.found == 1)
    }

    @Test func againComesBackAtTheEnd() {
        var session = QuizSession(cards: [card("a", .name), card("b", .name)])
        session.reveal(chosenMuscle: nil)
        _ = session.rate(.again, at: t0)
        #expect(session.queue.map(\.muscleID) == ["b", "a"])
        #expect(session.remaining == 2)
    }

    @Test func emptySessionIsFinished() {
        #expect(QuizSession(cards: []).phase == .finished)
    }
}

private let muscles = [
    Muscle(id: "delta", latin: "M. deltoideus", german: "", region: "r", layer: 1, meshNodes: ["F1"]),
    Muscle(id: "supra", latin: "M. supraspinatus", german: "", region: "r", layer: 2, meshNodes: ["F2"]),
    Muscle(id: "sub", latin: "M. subscapularis", german: "", region: "r", layer: 3, meshNodes: ["F3"]),
]

@Suite("Lernen")
struct LearnSessionTests {
    @Test func walkThroughAndFinish() {
        var session = LearnSession(muscles: muscles)
        #expect(session.progressText == "1 / 3")
        let first = session.next()
        #expect(first?.id == "delta")
        #expect(session.current?.id == "supra")
        let back = session.previous()
        let atStart = session.previous()
        #expect(back)
        #expect(!atStart)
        _ = session.next(); _ = session.next()
        let last = session.next()
        #expect(last?.id == "sub")
        #expect(session.finished)
        #expect(session.current == nil)
        let beyond = session.next()
        #expect(beyond == nil)
        let reopened = session.previous()
        #expect(reopened)
        #expect(session.current?.id == "sub")
    }

    @Test func appearanceHighlightsAndIsolates() {
        var state = InspectState(muscles: muscles)
        state.handle(.confirm, canPlace: true)
        state.handle(.cycleLayers)
        var session = LearnSession(muscles: muscles)
        var look = ModelAppearance.learn(state, session: session)
        #expect(look.highlighted == "delta")
        #expect(look.visible == ["delta", "supra", "sub"], "der aktuelle Muskel bleibt trotz Schichtfilter sichtbar")
        #expect(look.dimOthers)
        session.toggleIsolation()
        look = ModelAppearance.learn(state, session: session)
        #expect(look.visible == ["delta"])
    }

    @Test func quizAppearanceDependsOnCardType() {
        var state = InspectState(muscles: muscles)
        state.handle(.confirm, canPlace: true)
        state.gaze(at: "supra")
        var find = QuizSession(cards: [card("sub", .find)])
        #expect(ModelAppearance.quiz(state, session: find).highlighted == "supra")
        find.reveal(chosenMuscle: "supra")
        #expect(ModelAppearance.quiz(state, session: find).highlighted == "sub")
        let name = QuizSession(cards: [card("sub", .name)])
        let look = ModelAppearance.quiz(state, session: name)
        #expect(look.highlighted == "sub" && look.dimOthers)
    }
}

@Suite("Modus-Menü und Regionen")
struct ModeMenuTests {
    let regions = [
        RegionInfo(id: "schulter", title: "Schulter", asset: "schulter", order: 1, heightMeters: 0.48),
        RegionInfo(id: "bein", title: "Bein", asset: "bein", order: 4, heightMeters: 1.03),
    ]

    @Test func navigateChooseAndSwitchRegion() {
        var menu = ModeMenu(regions: regions, currentRegion: "schulter", currentMode: .inspect, dueCount: 3)
        #expect(menu.rows.first { $0.isSelected }?.label == "Inspizieren")
        #expect(menu.rows.first { $0.item == .quiz }?.value == "3 Karten fällig")
        let down = menu.handle(.navigate(.down))
        let choose = menu.handle(.confirm)
        let sideways = menu.handle(.navigate(.left))
        #expect(down == .none)
        #expect(choose == .choose(.quiz))
        #expect(sideways == .rejected, "links/rechts nur in der Regionszeile")
        _ = menu.handle(.navigate(.down))
        let toLeg = menu.handle(.navigate(.right))
        let wrap = menu.handle(.navigate(.right))
        let close = menu.handle(.modeMenu)
        #expect(toLeg == .regionChanged("bein"))
        #expect(wrap == .regionChanged("schulter"))
        #expect(close == .close)
    }

    @Test func shippedRegionsDecodeAndScale() throws {
        let repo = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: repo.appendingPathComponent("AnatomyXR/Resources/Anatomy/regions.json"))
        let list = try RegionInfo.decodeList(data)
        #expect(list.map(\.id) == ["schulter", "arm", "huefte", "bein", "rumpf"])
        let catalog = try AnatomyCatalog(musclesJSON: Data(contentsOf: repo.appendingPathComponent("AnatomyXR/Resources/Anatomy/muscles.json")))
        for region in list {
            #expect(!catalog.muscles(inRegion: region.id).isEmpty, "\(region.id) ohne Muskeln")
        }
        #expect(regions[0].initialScale == 1)
        #expect(abs(regions[1].initialScale - Float(0.6 / 1.03)) < 1e-6)
    }
}

@Suite("Belegung")
struct BindingProfileTests {
    @Test func defaultsHaveNoConflicts() {
        for context in BindingContext.allCases {
            let keys = context.defaults.map { "\($0.button)|\(String(describing: $0.modifier))|\($0.trigger)" }
            #expect(Set(keys).count == keys.count, "Doppelbelegung in \(context)")
        }
    }

    @Test func reassignSwapsConflictingButtons() throws {
        var profile = BindingProfile.standard
        let list = profile.bindings(for: .quiz)
        let again = try #require(list.firstIndex { $0.action == .rate(.again) })
        let hard = try #require(list.firstIndex { $0.action == .rate(.hard) })
        profile.reassign(.quiz, index: again, button: .x, modifier: nil)
        #expect(profile.bindings(for: .quiz)[again].button == .x)
        #expect(profile.bindings(for: .quiz)[hard].button == .b)
        #expect(profile.isCustomized(.quiz))
        #expect(!profile.isCustomized(.learn))
        profile.reset(.quiz)
        #expect(profile.bindings(for: .quiz) == DefaultBindings.quiz)
    }

    @Test func toggleTriggerRefusesTakenCombination() throws {
        var profile = BindingProfile.standard
        let list = profile.bindings(for: .inspect)
        let hide = try #require(list.firstIndex { $0.action == .hideTarget })
        let refused = profile.toggleTrigger(.inspect, index: hide)
        #expect(!refused, "X lang ist schon „isolieren“")
        let next = try #require(list.firstIndex { $0.action == .selectNext })
        let toggled = profile.toggleTrigger(.inspect, index: next)
        #expect(toggled)
        #expect(profile.bindings(for: .inspect)[next].trigger == .longPress)
    }

    @Test func profileRoundTripsAsJSON() throws {
        var profile = BindingProfile.standard
        profile.reassign(.learn, index: 0, button: .rightShoulder, modifier: nil)
        let decoded = try JSONDecoder().decode(BindingProfile.self, from: JSONEncoder().encode(profile))
        #expect(decoded == profile)
        #expect(decoded.bindings(for: .learn)[0].button == .rightShoulder)
    }
}
