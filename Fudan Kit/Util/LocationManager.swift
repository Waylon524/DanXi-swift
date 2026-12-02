import MapKit

public struct LocationManager {
    static let campusTable: [Character: (name: String, radius: CLLocationDistance)] = [
        "J": ("复旦大学江湾校区", 900),
        "Z": ("复旦大学张江校区", 450),
        "F": ("复旦大学枫林校区", 350),
        "H": ("复旦大学邯郸校区", 1000)
    ]
    
    public static func getCampusName(for location: String) -> String {
        return campusTable[location.first ?? "H"]?.name ?? campusTable["H"]!.name
    }
    
    public static func getCampusRadius(for location: String) -> CLLocationDistance {
        return campusTable[location.first ?? "H"]?.radius ?? campusTable["H"]!.radius
    }
    
    static let locationTable: [(prefix: String, name: String)] = [
        (Building.hgx.rawValue, "光华楼西辅楼"),
        (Building.hgd.rawValue, "光华楼东辅楼"),
        (Building.h6.rawValue,  "第六教学楼"),
        (Building.h5.rawValue,  "第五教学楼"),
        (Building.h4.rawValue,  "第四教学楼"),
        (Building.h3.rawValue,  "第三教学楼"),
        (Building.h2.rawValue,  "第二教学楼"),
        ("H逸夫楼", "邯郸校区逸夫楼"),
        ("JA", "江湾校区教学楼A号楼"),
        ("JB", "江湾校区智华楼"),
        ("Z1", "张江校区1号教学楼"),
        ("Z2", "张江校区2号教学楼"),
        ("Z实验教学中心", "张江校区实验教学中心"),
        ("F1", "上海医学院第1教学楼"),
        ("F2", "上海医学院第2教学楼"),
        ("H", "邯郸校区"),
        (Building.hq.rawValue,  "新闻学院"),
        (Building.j.rawValue,   "江湾校区"),
        (Building.z.rawValue,   "张江校区"),
        (Building.f.rawValue,   "枫林校区")
    ]
    
    public static func getLocationName(for location: String) -> String {
        let base = "复旦大学"
        if let match = locationTable.first(where: { location.hasPrefix($0.prefix) }) {
            return base + match.name + String(location.dropFirst(match.prefix.count))
        }
        return base + location.dropFirst(1)
    }

    static func calendarLocation(for location: String) -> String {
        let rooms = location.split(omittingEmptySubsequences: false) { $0 == "," || $0 == "，" }
        let buildings = rooms.compactMap { calendarBuilding(for: $0) }
        guard buildings.count == rooms.count,
              let building = buildings.first,
              buildings.allSatisfy({ $0 == building }) else {
            return location
        }

        return "\(location.trimmingCharacters(in: .whitespacesAndNewlines))\n\(building)"
    }

    private static func calendarBuilding(for room: Substring) -> String? {
        let code = room.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard let campusCode = code.first,
              let campus = campusTable[campusCode]?.name,
              let building = locationTable.first(where: { $0.prefix.count > 1 && code.hasPrefix($0.prefix) }) else {
            return nil
        }

        let roomNumber = code.dropFirst(building.prefix.count).trimmingCharacters(in: .whitespaces)
        guard roomNumber.wholeMatch(of: /[0-9]+[A-Z]?(?:\s*(?:\([^()]*\)|（[^（）]*）))?/) != nil else {
            return nil
        }

        let university = "复旦大学"
        let campusName = campus.dropFirst(university.count)
        return building.name.hasPrefix(campusName) ? university + building.name : campus + building.name
    }
    
    public static func searchLocation(_ query: String) async throws -> MKMapItem? {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        let search = MKLocalSearch(request: request)
        let response = try await search.start()
        return response.mapItems.first
    }
    
    public static func validateLocation(_ location: String) async -> Bool {
        guard !location.trimmingCharacters(in: .whitespaces).isEmpty else {
            return false
        }
        
        let campusName = getCampusName(for: location)
        let locationName = getLocationName(for: location)
        
        do {
            guard let campusCoordinate = try await searchLocation(campusName)?.placemark.coordinate,
                  let locationCoordinate = try await searchLocation(locationName)?.placemark.coordinate else {
                return false
            }
            
            let campusLocation = CLLocation(latitude: campusCoordinate.latitude, longitude: campusCoordinate.longitude)
            let targetLocation = CLLocation(latitude: locationCoordinate.latitude, longitude: locationCoordinate.longitude)
            return targetLocation.distance(from: campusLocation) <= getCampusRadius(for: location)
        } catch {
            return false
        }
    }
}
