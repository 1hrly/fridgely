import Foundation
#if !IPHONE_PREVIEW
import HealthKit
#endif

nonisolated enum MealContext {
    #if !IPHONE_PREVIEW
    private static var testing: Bool { ProcessInfo.processInfo.arguments.contains("-uiTesting") }

    static func enableWorkouts() async throws {
        guard !testing, HKHealthStore.isHealthDataAvailable() else { throw CocoaError(.featureUnsupported) }
        try await HKHealthStore().requestAuthorization(toShare: [], read: [HKObjectType.workoutType()])
    }

    static func recovery(enabled: Bool) async -> Bool {
        guard enabled, !testing, HKHealthStore.isHealthDataAvailable() else { return false }
        let predicate = HKQuery.predicateForSamples(withStart: Calendar.current.startOfDay(for: .now),
                                                    end: .now, options: .strictStartDate)
        let query = HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: [])
        guard let workouts = try? await query.result(for: HKHealthStore()) else { return false }
        return workouts.reduce(0) { $0 + $1.duration } >= 45 * 60
    }

    static func weather(city: String) async -> String? {
        guard !testing, !city.isEmpty else { return nil }
        struct City: Decodable {
            struct Place: Decodable { let latitude: Double; let longitude: Double }
            let results: [Place]
        }
        struct Forecast: Decodable {
            struct Current: Decodable { let temperature_2m: Double; let precipitation: Double }
            let current: Current
        }
        do {
            let lookup = URL(string: "https://geocoding-api.open-meteo.com/v1/search")!
                .appending(queryItems: [.init(name: "name", value: city), .init(name: "count", value: "1")])
            let (data, _) = try await URLSession.shared.data(for: URLRequest(url: lookup, timeoutInterval: 3))
            guard let place = try JSONDecoder().decode(City.self, from: data).results.first else { return nil }
            let forecast = URL(string: "https://api.open-meteo.com/v1/forecast")!.appending(queryItems: [
                .init(name: "latitude", value: String(place.latitude)), .init(name: "longitude", value: String(place.longitude)),
                .init(name: "current", value: "temperature_2m,precipitation")
            ])
            let (response, _) = try await URLSession.shared.data(for: URLRequest(url: forecast, timeoutInterval: 3))
            let current = try JSONDecoder().decode(Forecast.self, from: response).current
            if current.precipitation > 0 { return "rainy" }
            return current.temperature_2m >= 26 ? "hot" : current.temperature_2m <= 12 ? "cold" : "mild"
        } catch {
            return nil
        }
    }
    #endif
}
