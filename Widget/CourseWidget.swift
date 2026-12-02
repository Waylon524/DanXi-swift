import FudanKit
import SwiftUI
import WidgetKit

struct CourseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: CourseWidgetSchedule.kind, provider: CourseWidgetProvider()) { entry in
            CourseWidgetView(entry: entry)
        }
        .configurationDisplayName("Class Schedule")
        .description("See your upcoming classes on the Home Screen or Lock Screen.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    }
}

private typealias Lesson = CourseWidgetSchedule.Lesson

private struct CourseWidgetEntry: TimelineEntry {
    let date: Date
    let availability: CourseWidgetSchedule.Availability

    static var preview: Self {
        let calendar = CourseWidgetSchedule.calendar
        let today = calendar.startOfDay(for: .now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let date = today.addingTimeInterval(12 * 3600 + 48 * 60)
        let lessons = [
            Lesson(name: "细胞生物学", location: "H3401", start: today.addingTimeInterval(35_700), end: today.addingTimeInterval(41_700)),
            Lesson(name: "生物化学", location: "H2214", start: today.addingTimeInterval(48_600), end: today.addingTimeInterval(54_600)),
            Lesson(name: "分子生物学", location: "H4201", start: today.addingTimeInterval(55_500), end: today.addingTimeInterval(61_500)),
            Lesson(name: "生物统计学", location: "H5306", start: today.addingTimeInterval(66_600), end: today.addingTimeInterval(72_600)),
            Lesson(name: "生理学", location: "H4202", start: today.addingTimeInterval(73_200), end: today.addingTimeInterval(76_200)),
            Lesson(name: "遗传学", location: "H3104", start: tomorrow.addingTimeInterval(35_700), end: tomorrow.addingTimeInterval(41_700)),
            Lesson(name: "微生物学", location: "H3106", start: tomorrow.addingTimeInterval(42_300), end: tomorrow.addingTimeInterval(45_300)),
            Lesson(name: "生物信息学", location: "HGX301", start: tomorrow.addingTimeInterval(48_600), end: tomorrow.addingTimeInterval(54_600)),
            Lesson(name: "免疫学", location: "H6107", start: tomorrow.addingTimeInterval(55_500), end: tomorrow.addingTimeInterval(61_500)),
            Lesson(name: "发育生物学", location: "H4201", start: tomorrow.addingTimeInterval(66_600), end: tomorrow.addingTimeInterval(69_600)),
            Lesson(name: "神经生物学", location: "H4202", start: tomorrow.addingTimeInterval(70_200), end: tomorrow.addingTimeInterval(73_200))
        ]
        return .init(date: date, availability: .ready(semesterID: 1, lessons: lessons))
    }
}

private struct CourseWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> CourseWidgetEntry {
        .preview
    }

    func getSnapshot(in context: Context, completion: @escaping (CourseWidgetEntry) -> Void) {
        completion(context.isPreview ? .preview : CourseWidgetEntry(date: .now, availability: CourseWidgetSchedule.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CourseWidgetEntry>) -> Void) {
        let now = Date.now
        let availability = CourseWidgetSchedule.load()
        let entry = CourseWidgetEntry(date: now, availability: availability)
        guard case let .ready(_, lessons) = availability else {
            completion(Timeline(entries: [entry], policy: .never))
            return
        }

        let calendar = CourseWidgetSchedule.calendar
        let today = calendar.startOfDay(for: now)
        let midnight = calendar.date(byAdding: .day, value: 1, to: today)!
        let horizon = calendar.date(byAdding: .day, value: 2, to: today)!
        let changes = Set(lessons.flatMap { [$0.start, $0.end] } + [midnight])
            .filter { now < $0 && $0 < horizon }
            .sorted()
        let entries = [entry] + changes.map { CourseWidgetEntry(date: $0, availability: availability) }
        completion(Timeline(entries: entries, policy: .after(horizon)))
    }
}

private struct CourseWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @ScaledMetric(relativeTo: .title) private var timeSize = 28

    let entry: CourseWidgetEntry

    private let calendar = CourseWidgetSchedule.calendar
    private var accent: Color {
        colorScheme == .dark ? Color(red: 0.41, green: 0.85, blue: 0.93) : Color(red: 0, green: 0.43, blue: 0.51)
    }

    private var today: Date { calendar.startOfDay(for: entry.date) }
    private var tomorrow: Date { calendar.date(byAdding: .day, value: 1, to: today)! }
    private var dayRowLimit: Int { dynamicTypeSize.isAccessibilitySize ? 2 : 5 }

    var body: some View {
        WidgetWrapper(failed: false) {
            Group {
                switch entry.availability {
                case .needsSync:
                    status("Open Danta to Sync Your Schedule", icon: "calendar.badge.exclamationmark")
                        .widgetURL(CourseWidgetLink().url)
                case let .needsSemesterStart(semesterID):
                    status("Set the Semester Start Date in Danta", icon: "calendar.badge.exclamationmark")
                        .widgetURL(CourseWidgetLink(semesterID: semesterID, requestsSemesterStart: true).url)
                case let .ready(semesterID, lessons):
                    schedule(semesterID: semesterID, lessons: lessons)
                        .privacySensitive()
                }
            }
        }
        .environment(\.calendar, calendar)
        .environment(\.timeZone, calendar.timeZone)
    }

    @ViewBuilder
    private func schedule(semesterID: Int, lessons: [Lesson]) -> some View {
        let upcoming = Array(lessons.lazy.filter { $0.start > entry.date }.prefix(4))
        if family == .systemLarge {
            let todayClasses = lessons.filter { calendar.isDate($0.start, inSameDayAs: today) }
            let tomorrowClasses = lessons.filter { calendar.isDate($0.start, inSameDayAs: tomorrow) }
            let showsOverflow = max(todayClasses.count, tomorrowClasses.count) > dayRowLimit
            HStack(spacing: 8) {
                dayColumn(today, title: "Today", semesterID: semesterID, classes: todayClasses, next: upcoming.first, showsOverflow: showsOverflow)
                Divider()
                dayColumn(tomorrow, title: "Tomorrow", semesterID: semesterID, classes: tomorrowClasses, next: upcoming.first, showsOverflow: showsOverflow)
            }
            .padding(.vertical, 4)
            .widgetURL(CourseWidgetLink(date: today, semesterID: semesterID).url)
        } else if let next = upcoming.first {
            let link = CourseWidgetLink(date: next.start, semesterID: semesterID).url
            switch family {
            case .systemMedium:
                HStack(spacing: 9) {
                    Link(destination: link) {
                        nextCourse(next)
                    }
                    .frame(maxWidth: .infinity)
                    Divider()
                    laterCourses(Array(upcoming.dropFirst()), next: next, semesterID: semesterID)
                }
                .buttonStyle(.plain)
                .widgetURL(link)
            case .accessoryRectangular:
                lockScreen(next).widgetURL(link)
            default:
                nextCourse(next).widgetURL(link)
            }
        } else {
            status("No Upcoming Classes", icon: "calendar")
                .widgetURL(CourseWidgetLink(date: today, semesterID: semesterID).url)
        }
    }

    private func status(_ message: LocalizedStringKey, icon: String) -> some View {
        Label(message, systemImage: icon)
            .font(family == .accessoryRectangular ? .caption : .footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func nextCourse(_ lesson: Lesson) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label { upcomingDay(for: lesson.start, sameDay: "Next Class") } icon: {
                Image(systemName: "calendar")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(accent)

            Spacer(minLength: 6)

            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(verbatim: clock(lesson.start))
                    .font(.system(size: timeSize, weight: .bold))
                    .padding(.leading, -2)
                Text(verbatim: clock(lesson.end))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.75)

            Text(lesson.name)
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .padding(.top, 4)
            Text(lesson.location)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.top, 3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lessonDescription(lesson))
    }

    private func laterCourses(_ lessons: [Lesson], next: Lesson, semesterID: Int) -> some View {
        let rowLimit = dynamicTypeSize.isAccessibilitySize ? 2 : 3
        let visibleLessons = lessons.prefix(rowLimit)
        return VStack(alignment: .leading, spacing: 3) {
            if lessons.isEmpty {
                Text("No More Upcoming Classes")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                ForEach(visibleLessons) { lesson in
                    let isSameDay = calendar.isDate(lesson.start, inSameDayAs: next.start)
                    Link(destination: CourseWidgetLink(date: lesson.start, semesterID: semesterID).url) {
                        courseRow(lesson, dayLabel: isSameDay ? nil : upcomingDay(for: lesson.start, sameDay: "Today"))
                    }
                }
                ForEach(visibleLessons.count..<rowLimit, id: \.self) { _ in
                    Spacer(minLength: 0)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func dayColumn(
        _ day: Date, title: LocalizedStringKey, semesterID: Int, classes: [Lesson], next: Lesson?, showsOverflow: Bool
    ) -> some View {
        let visibleClasses = classes.prefix(dayRowLimit)
        let remainingCount = classes.count - visibleClasses.count
        return Link(destination: CourseWidgetLink(date: day, semesterID: semesterID).url) {
            VStack(alignment: .leading, spacing: 4) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title3.weight(.semibold))
                    Text(day, format: dateStyle.month(.defaultDigits).day().weekday(.abbreviated))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(.leading, 4)
                .padding(.bottom, 6)
                if classes.isEmpty {
                    Text("No Classes")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                        .frame(maxHeight: .infinity, alignment: .topLeading)
                } else {
                    ForEach(visibleClasses) { lesson in
                        courseRow(lesson, isNext: lesson.id == next?.id)
                    }
                    ForEach(visibleClasses.count..<dayRowLimit, id: \.self) { _ in
                        Spacer(minLength: 0)
                    }
                }
                if showsOverflow {
                    Text("+\(remainingCount) classes")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                        .padding(.top, 8)
                        .opacity(remainingCount == 0 ? 0 : 1)
                        .accessibilityHidden(remainingCount == 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .buttonStyle(.plain)
    }

    private func courseRow(_ lesson: Lesson, isNext: Bool = false, dayLabel: Text? = nil) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 4) {
            GridRow(alignment: .firstTextBaseline) {
                Text(verbatim: clock(lesson.start))
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(lesson.name).font(.footnote.weight(.semibold))
                    if let dayLabel {
                        Spacer(minLength: 0)
                        dayLabel
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .layoutPriority(1)
                    }
                }
            }
            GridRow(alignment: .firstTextBaseline) {
                Text(verbatim: clock(lesson.end)).monospacedDigit()
                HStack(spacing: 3) {
                    Text(lesson.location)
                    Spacer(minLength: 0)
                    if isNext {
                        Text("Next Class").font(.caption2.weight(.semibold)).foregroundStyle(accent)
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .foregroundStyle(lesson.end <= entry.date ? Color.secondary : Color.primary)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background {
            if isNext {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(accent.opacity(0.09))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lessonDescription(lesson))
    }

    private func lockScreen(_ lesson: Lesson) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                if !calendar.isDate(lesson.start, inSameDayAs: entry.date) {
                    upcomingDay(for: lesson.start, sameDay: "Today")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text(verbatim: clock(lesson.start)).font(.headline).monospacedDigit()
                Spacer(minLength: 1)
                Text(lesson.location).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.72)
            Text(lesson.name).font(.caption.weight(.medium)).lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lessonDescription(lesson, includesEnd: false))
    }

    private var dateStyle: Date.FormatStyle {
        Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
    }

    private func upcomingDay(for date: Date, sameDay: LocalizedStringKey) -> Text {
        if calendar.isDate(date, inSameDayAs: today) { return Text(sameDay) }
        if calendar.isDate(date, inSameDayAs: tomorrow) { return Text("Tomorrow") }
        return Text(date, format: dateStyle.month(.defaultDigits).day())
    }

    private func clock(_ date: Date) -> String {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", components.hour ?? 0, components.minute ?? 0)
    }

    private func lessonDescription(_ lesson: Lesson, includesEnd: Bool = true) -> Text {
        let day = lesson.start.formatted(dateStyle.month(.defaultDigits).day())
        if includesEnd {
            return Text("\(day), \(clock(lesson.start)) to \(clock(lesson.end)), \(lesson.name), \(lesson.location)")
        }
        return Text("\(day), \(clock(lesson.start)), \(lesson.name), \(lesson.location)")
    }
}

@available(iOS 17, *)
#Preview("Small", as: .systemSmall) {
    CourseWidget()
} timeline: {
    CourseWidgetEntry.preview
    CourseWidgetEntry(date: .now, availability: .needsSync)
}

@available(iOS 17, *)
#Preview("Medium", as: .systemMedium) {
    CourseWidget()
} timeline: {
    CourseWidgetEntry.preview
}

@available(iOS 17, *)
#Preview("Large", as: .systemLarge) {
    CourseWidget()
} timeline: {
    CourseWidgetEntry.preview
}

@available(iOS 17, *)
#Preview("Lock Screen", as: .accessoryRectangular) {
    CourseWidget()
} timeline: {
    CourseWidgetEntry.preview
}
