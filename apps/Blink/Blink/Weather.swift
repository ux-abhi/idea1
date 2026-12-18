// © Pexilim
#if os(macOS)
import CoreLocation
import SwiftUI
import WeatherKit

/// The Weather widget's data: Apple Weather near the Mac's location, fetched at most every 30 minutes. The location
/// goes only to Apple; nothing is saved.
@MainActor @Observable
final class WeatherStore {
    static let shared = WeatherStore()

    enum State {
        case loading
        case noLocation
        case failed
        case ready(CurrentWeather, today: DayWeather?, attribution: WeatherAttribution?)
    }
    private(set) var state = State.loading
    private var fetchedAt: Date?
    private var fetching = false
    private(set) var lastError = ""

    func refresh() async {
        if let fetchedAt, fetchedAt.timeIntervalSinceNow > -1800, case .ready = state { return }
        guard !fetching else { return }
        fetching = true
        defer { fetching = false }
        guard let location = await Self.location() else { state = .noLocation; return }
        do {
            let (current, daily) = try await WeatherService.shared.weather(for: location, including: .current, .daily)
            let attribution = try? await WeatherService.shared.attribution
            state = .ready(current, today: daily.first, attribution: attribution)
            fetchedAt = .now
        } catch {
            if case .ready = state { return } // keep the last good weather
            #if DEBUG
            lastError = String(describing: error) // shown in the tile, Debug builds only
            #endif
            state = .failed
        }
    }

    /// One location fix; macOS asks the first time. nil when the person said no or none came within 20 seconds.
    private static func location() async -> CLLocation? {
        let finder = LocationFinder()
        return await withCheckedContinuation { continuation in finder.find { continuation.resume(returning: $0) } }
    }
}

/// CLLocationManager's delegate, for one fix: liveUpdates never answered in a menu-bar app.
@MainActor
private final class LocationFinder: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var done: ((CLLocation?) -> Void)?
    private var keepAlive: LocationFinder?

    func find(then done: @escaping (CLLocation?) -> Void) {
        self.done = done
        keepAlive = self // until it answers
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced // the town is enough for weather
        Task { try? await Task.sleep(for: .seconds(20)); finish(nil) }
        decide()
    }

    private func decide() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization() // answers in locationManagerDidChangeAuthorization
        case .authorizedAlways, .authorized: manager.requestLocation()
        default: finish(nil)
        }
    }

    private func finish(_ location: CLLocation?) {
        guard let done else { return }
        self.done = nil
        done(location)
        keepAlive = nil
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus != .notDetermined { decide() }
    }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { finish(locations.last) }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) { finish(nil) }
}

/// Now, the condition, today's high and low, and Apple's required Weather credit.
struct WeatherWidget: View {
    var store = WeatherStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: NotchWidget.weather.icon).font(.caption2.weight(.bold)).foregroundStyle(.white)
                    .frame(width: 18, height: 18).background(NotchWidget.weather.tint, in: .rect(cornerRadius: 5))
                Text(NotchWidget.weather.title).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
            }
            .accessibilityHidden(true)
            content
        }
        .widgetCard()
        .task { await store.refresh() }
    }

    @ViewBuilder
    private var content: some View {
        switch store.state {
        case .loading:
            Text("Finding the weather…").font(.callout).foregroundStyle(.white.opacity(0.6))
        case .noLocation:
            Text("Allow Location for Blink to see the weather.").font(.caption).foregroundStyle(.white.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
            Button("Open Settings") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")!)
            }
            .font(.caption.weight(.semibold)).buttonStyle(PressStyle())
        case .failed:
            Text("Weather isn't available right now. \(store.lastError)").font(.caption).foregroundStyle(.white.opacity(0.6))
        case .ready(let now, let today, let attribution):
            HStack(spacing: 10) {
                Image(systemName: now.symbolName).symbolRenderingMode(.multicolor).font(.title)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(now.temperature.formatted(.measurement(width: .narrow, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0)))))
                        .font(.title2.weight(.semibold)).monospacedDigit()
                    Text(now.condition.description).font(.caption).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            if let today {
                Text("H \(short(today.highTemperature))  L \(short(today.lowTemperature))")
                    .font(.caption2).foregroundStyle(.white.opacity(0.55))
                    .accessibilityLabel("High \(short(today.highTemperature)), low \(short(today.lowTemperature))")
            }
            if let attribution {
                // Apple's terms: show the Weather mark and link its data sources.
                Link(destination: attribution.legalPageURL) {
                    HStack(spacing: 2) { Image(systemName: "apple.logo"); Text("Weather") }
                        .font(.caption2).foregroundStyle(.white.opacity(0.4))
                        .accessibilityElement(children: .ignore).accessibilityLabel("Apple Weather data sources")
                }
                .help("Weather data sources")
            }
        }
    }

    private func short(_ temperature: Measurement<UnitTemperature>) -> String {
        temperature.formatted(.measurement(width: .narrow, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0))))
    }
}
#endif
