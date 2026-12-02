import SwiftUI
import Combine
import FudanKit

public class CampusNavigator: ObservableObject {
    public let campusSection = PassthroughSubject<String, Never>()
    @Published private(set) var pendingCourseWidget: CourseWidgetLink?
    
    public init() { }

    @MainActor
    public func openCourseWidget(_ link: CourseWidgetLink) {
        pendingCourseWidget = link
    }

    @MainActor
    func consumeCourseWidget() -> CourseWidgetLink? {
        guard let link = pendingCourseWidget else { return nil }
        pendingCourseWidget = nil
        return link
    }
}
