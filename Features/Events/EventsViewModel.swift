import Foundation
import Observation

@MainActor
@Observable
final class EventsViewModel {
    private(set) var events: [AppEvent] = []
    private(set) var isLoading = false
    private(set) var loadFailed = false
    var month: Date
    var selectedDay: Date?

    let repository: EventRepository
    let xp: XPAwarding
    private let now: () -> Date

    init(repository: EventRepository, xp: XPAwarding, now: @escaping () -> Date = Date.init) {
        self.repository = repository
        self.xp = xp
        self.now = now
        self.month = now()
    }

    func load() async {
        isLoading = true; loadFailed = false
        defer { isLoading = false }
        do { events = try await repository.events() } catch { loadFailed = true }
    }

    func shiftMonth(_ delta: Int) {
        if let next = EventCalendar.calendar.date(byAdding: .month, value: delta, to: month) { month = next; selectedDay = nil }
    }

    func hasEvent(on day: Date) -> Bool {
        let text = EventCalendar.text(from: day)
        return events.contains { $0.dateText == text }
    }

    /// Dia escolhido, ou todos os eventos do mês exibido.
    var displayed: [AppEvent] {
        if let day = selectedDay {
            let text = EventCalendar.text(from: day)
            return events.filter { $0.dateText == text }
        }
        let prefix = String(EventCalendar.text(from: month).prefix(7))
        return events.filter { $0.dateText.hasPrefix(prefix) }
    }

    func detail(for event: AppEvent, userID: String?) -> EventDetailViewModel {
        EventDetailViewModel(event: event, userID: userID, repository: repository, xp: xp, now: now)
    }
}

enum EventCheckInResult: Equatable {
    case success(xp: Int)
    case alreadyDone
    case wrongCode
    case notToday
    case failed
}

@MainActor
@Observable
final class EventDetailViewModel {
    let event: AppEvent
    private let userID: String?
    private let repository: EventRepository
    private let xp: XPAwarding
    private let now: () -> Date

    private(set) var ticket: EventTicket?
    private(set) var likes = 0
    private(set) var followers = 0
    private(set) var isLiked = false
    private(set) var isFollowing = false
    private(set) var isLoading = false
    private(set) var isWorking = false
    private(set) var checkInResult: EventCheckInResult?
    private(set) var notice: String?

    init(event: AppEvent, userID: String?, repository: EventRepository, xp: XPAwarding, now: @escaping () -> Date = Date.init) {
        self.event = event; self.userID = userID; self.repository = repository; self.xp = xp; self.now = now
    }

    var isSignedIn: Bool { userID != nil }
    var canCheckIn: Bool { event.isFree && ticket == nil && isSignedIn }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        likes = (try? await repository.likeCount(eventID: event.id)) ?? 0
        followers = (try? await repository.followCount(eventID: event.id)) ?? 0
        guard let userID else { return }
        ticket = try? await repository.myTicket(eventID: event.id, userID: userID)
        isLiked = (try? await repository.isLiked(eventID: event.id, userID: userID)) ?? false
        isFollowing = (try? await repository.isFollowing(eventID: event.id, userID: userID)) ?? false
    }

    func toggleLike() async {
        guard let userID, !isWorking else { return }
        isWorking = true; defer { isWorking = false }
        let target = !isLiked
        do {
            try await repository.setLiked(target, eventID: event.id, userID: userID)
            isLiked = target
            likes = max(0, likes + (target ? 1 : -1))
        } catch { notice = "Não foi possível curtir agora." }
    }

    func toggleFollow() async {
        guard let userID, !isWorking else { return }
        isWorking = true; defer { isWorking = false }
        let target = !isFollowing
        do {
            try await repository.setFollowing(target, eventID: event.id, userID: userID)
            isFollowing = target
            followers = max(0, followers + (target ? 1 : -1))
        } catch { notice = "Não foi possível seguir agora." }
    }

    func checkIn(qr: String) async {
        guard let userID, event.isFree, !isWorking else { return }
        guard let code = EventCheckInRules.eventID(fromQR: qr), code == event.id.lowercased() else { checkInResult = .wrongCode; return }
        guard EventCheckInRules.isToday(event, now: now()) else { checkInResult = .notToday; return }
        isWorking = true; defer { isWorking = false }
        do {
            guard let done = try await repository.checkIn(eventID: event.id, userID: userID) else { checkInResult = .alreadyDone; return }
            ticket = done
            let award = await xp.award(action: "ATTEND_EVENT", reference: event.id)
            checkInResult = .success(xp: award.awarded ? award.amount : 0)
        } catch { checkInResult = .failed }
    }

    func clearCheckInResult() { checkInResult = nil }
    func clearNotice() { notice = nil }
}
