import Foundation
import Utils
#if !os(watchOS)
import Disk
#endif
#if os(iOS)
import WidgetKit
#endif

public enum CourseWidgetSchedule {
    public static let kind = "course.fudan.edu.cn"

    public static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    public struct Lesson: Identifiable, Sendable {
        public let id: UUID
        public let name: String
        public let location: String
        public let start: Date
        public let end: Date

        public init(name: String, location: String, start: Date, end: Date) {
            id = UUID()
            self.name = name
            self.location = location
            self.start = start
            self.end = end
        }
    }

    public enum Availability: Sendable {
        case needsSync
        case needsSemesterStart(semesterID: Int)
        case ready(semesterID: Int, lessons: [Lesson])
    }

    private struct Cache: Codable {
        let sessionID: String
        var semester: Semester
        var manualStartDate: Date?
        let courses: [Course]
    }

    private static let path = "fdutools/course-widget.json"
    private static let sessionKey = "course-widget-session"
    private static let hiddenCoursesKey = "course-widget-hidden-courses"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: "group.com.fduhole.danxi") }
    static var sessionID: String? { defaults?.string(forKey: sessionKey) }

    @MainActor
    static func updateSession(active: Bool, replacing: Bool = false) {
        guard let defaults, active != (sessionID != nil) || replacing else { return }
        if active {
            defaults.set(UUID().uuidString, forKey: sessionKey)
        } else {
            defaults.removeObject(forKey: sessionKey)
        }
        try? Disk.remove(path, from: .appGroup)
        reload()
    }

    @MainActor
    static func publish(semester: Semester, courses: [Course], sessionID: String?) {
        guard let sessionID, self.sessionID == sessionID else { return }
        defaults?.set(CourseSettings.shared.hiddenCourses, forKey: hiddenCoursesKey)
        let existing = activeCache()
        let manualStartDate = existing?.semester.semesterId == semester.semesterId ? existing?.manualStartDate : nil
        var semester = semester
        semester.startDate = manualStartDate ?? semester.startDate
        let cache = Cache(sessionID: sessionID, semester: semester, manualStartDate: manualStartDate, courses: courses)
        if (try? Disk.save(cache, to: .appGroup, as: path)) != nil {
            reload()
        }
    }

    @MainActor
    static func updateSemesterStart(_ semester: Semester) {
        guard var cache = activeCache(),
              cache.semester.semesterId == semester.semesterId else { return }
        cache.semester.startDate = semester.startDate
        cache.manualStartDate = semester.startDate
        if (try? Disk.save(cache, to: .appGroup, as: path)) != nil {
            reload()
        }
    }

    static func setHiddenCourses(_ codes: [String]) {
        guard let defaults, defaults.stringArray(forKey: hiddenCoursesKey) != codes else { return }
        defaults.set(codes, forKey: hiddenCoursesKey)
        reload()
    }

    private static func reload() {
        #if os(iOS)
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
        #endif
    }

    private static func activeCache() -> Cache? {
        guard let sessionID,
              let cache = try? Disk.retrieve(path, from: .appGroup, as: Cache.self),
              cache.sessionID == sessionID else { return nil }
        return cache
    }

    public static func load() -> Availability {
        guard let cache = activeCache() else { return .needsSync }
        guard let startDate = cache.semester.startDate else {
            return .needsSemesterStart(semesterID: cache.semester.semesterId)
        }
        let hiddenCodes = Set(defaults?.stringArray(forKey: hiddenCoursesKey) ?? [])
        return .ready(
            semesterID: cache.semester.semesterId,
            lessons: lessons(from: cache.courses, semesterStart: startDate, hiddenCodes: hiddenCodes)
        )
    }

    static func lessons(from courses: [Course], semesterStart: Date, hiddenCodes: Set<String>) -> [Lesson] {
        let calendar = Self.calendar
        let semesterDay = calendar.startOfDay(for: semesterStart)
        let timeSlots = ClassTimeSlot.list
        // Slot clocks are stored as wall times in the device calendar.
        let localCalendar = Calendar.current
        return courses.flatMap { course -> [Lesson] in
            guard !hiddenCodes.contains(course.code),
                  (0..<7).contains(course.weekday),
                  timeSlots.indices.contains(course.start),
                  timeSlots.indices.contains(course.end),
                  course.start <= course.end else { return [] }

            let startClock = localCalendar.dateComponents([.hour, .minute], from: timeSlots[course.start].start)
            let endClock = localCalendar.dateComponents([.hour, .minute], from: timeSlots[course.end].end)
            return Set(course.onWeeks).compactMap { week in
                guard (1...52).contains(week),
                      let day = calendar.date(byAdding: .day, value: (week - 1) * 7 + course.weekday, to: semesterDay),
                      let start = calendar.date(bySettingHour: startClock.hour ?? 0, minute: startClock.minute ?? 0, second: 0, of: day),
                      let end = calendar.date(bySettingHour: endClock.hour ?? 0, minute: endClock.minute ?? 0, second: 0, of: day)
                else { return nil }
                return Lesson(name: course.name, location: course.location, start: start, end: end)
            }
        }
        .sorted { ($0.start, $0.end, $0.name, $0.location) < ($1.start, $1.end, $1.name, $1.location) }
    }

    public static func week(containing date: Date, semesterStart: Date) -> Int? {
        let calendar = Self.calendar
        let start = calendar.startOfDay(for: semesterStart)
        let day = calendar.startOfDay(for: date)
        guard let days = calendar.dateComponents([.day], from: start, to: day).day, days >= 0 else { return nil }
        return days / 7 + 1
    }
}

public struct CourseWidgetLink: Hashable, Sendable {
    public let date: Date?
    public let semesterID: Int?
    public let requestsSemesterStart: Bool

    public init(date: Date? = nil, semesterID: Int? = nil, requestsSemesterStart: Bool = false) {
        self.date = date
        self.semesterID = semesterID
        self.requestsSemesterStart = requestsSemesterStart
    }

    public init?(url: URL) {
        guard url.scheme == "fduhole", url.host == "navigation", url.path == "/course",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let items = components.queryItems ?? []
        semesterID = items.first(where: { $0.name == "semester" })?.value.flatMap(Int.init)
        let timestamp = items.first(where: { $0.name == "date" })?.value.flatMap(Double.init)
        date = timestamp.flatMap { (0...4_102_444_800).contains($0) ? Date(timeIntervalSince1970: $0) : nil }
        requestsSemesterStart = items.contains { $0.name == "setup" && $0.value == "1" }
    }

    public var url: URL {
        var components = URLComponents()
        components.scheme = "fduhole"
        components.host = "navigation"
        components.path = "/course"
        var items: [URLQueryItem] = []
        if let date { items.append(URLQueryItem(name: "date", value: String(date.timeIntervalSince1970))) }
        if let semesterID { items.append(URLQueryItem(name: "semester", value: String(semesterID))) }
        if requestsSemesterStart { items.append(URLQueryItem(name: "setup", value: "1")) }
        components.queryItems = items.isEmpty ? nil : items
        return components.url!
    }
}
