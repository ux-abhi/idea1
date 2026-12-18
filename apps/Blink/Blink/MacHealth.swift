// © Pexilim
#if os(macOS)
import Darwin
import IOKit.ps
import SwiftUI

/// CPU, memory, battery and disk for the Today tab (notch edition). Read on this Mac only, never sent anywhere.
struct MacHealth: Equatable {
    var cpu: Double = 0      // 0...1, across all cores
    var memory: Double = 0   // used share of RAM
    var battery: Double?     // nil on a Mac without one
    var charging = false
    var disk: Double = 0     // used share of the startup disk

    /// CPU busy share between two tick samples (user, system, idle, nice).
    static func busy(from a: [UInt32], to b: [UInt32]) -> Double {
        guard a.count == 4, b.count == 4 else { return 0 }
        let d = zip(a, b).map { Double($1 &- $0) } // ticks wrap; &- keeps the difference right
        let total = d.reduce(0, +)
        return total > 0 ? min(max((total - d[2]) / total, 0), 1) : 0
    }

    static func cpuTicks() -> [UInt32] {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return [] }
        let t = info.cpu_ticks // (user, system, idle, nice)
        return [t.0, t.1, t.2, t.3]
    }

    static func memoryUsed() -> Double {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        guard result == KERN_SUCCESS else { return 0 }
        // Activity Monitor's "Memory Used": app memory + wired + compressed.
        let pages = Double(stats.internal_page_count) - Double(stats.purgeable_count) + Double(stats.wire_count) + Double(stats.compressor_page_count)
        return min(max(pages * Double(sysconf(_SC_PAGESIZE)) / Double(ProcessInfo.processInfo.physicalMemory), 0), 1)
    }

    static func batteryLevel() -> (level: Double, charging: Bool)? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  let now = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            return (Double(now) / Double(max), d[kIOPSIsChargingKey] as? Bool ?? false)
        }
        return nil
    }

    static func diskUsed() -> Double {
        let values = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        guard let total = values?.volumeTotalCapacity, total > 0,
              let free = values?.volumeAvailableCapacityForImportantUsage else { return 0 }
        return min(max(1 - Double(free) / Double(total), 0), 1)
    }
}

/// Four dashboard dials. Samples every 3 s only while the Today tab is on screen.
struct MacHealthCard: View {
    @State private var health = MacHealth()

    var body: some View {
        HStack(spacing: 8) {
            Dial(title: "CPU", value: health.cpu, symbol: "cpu")
            Dial(title: "Memory", value: health.memory, symbol: "memorychip")
            if let battery = health.battery {
                Dial(title: health.charging ? "Charging" : "Battery", value: battery,
                     symbol: health.charging ? "battery.100percent.bolt" : "battery.75percent", highIsGood: true)
            }
            Dial(title: "Disk", value: health.disk, symbol: "internaldrive")
        }
        .task {
            var last = MacHealth.cpuTicks()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(health == MacHealth() ? 0.5 : 3)) // first reading quickly
                let ticks = MacHealth.cpuTicks()
                let battery = MacHealth.batteryLevel()
                health = MacHealth(cpu: MacHealth.busy(from: last, to: ticks), memory: MacHealth.memoryUsed(),
                                   battery: battery?.level, charging: battery?.charging ?? false, disk: MacHealth.diskUsed())
                last = ticks
            }
        }
    }
}

/// A car-dashboard dial: a 270° arc that fills, the percentage in the middle.
private struct Dial: View {
    let title: String
    let value: Double
    let symbol: String
    var highIsGood = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var tint: Color {
        let load = highIsGood ? 1 - value : value
        return load > 0.85 ? .red : load > 0.65 ? .orange : .green
    }

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Circle().trim(from: 0, to: 0.75)
                    .stroke(.white.opacity(0.12), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                Circle().trim(from: 0, to: 0.75 * value)
                    .stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .animation(reduceMotion ? nil : .smooth, value: value)
            }
            .rotationEffect(.degrees(135)) // the gap sits at the bottom, like a speedometer
            .overlay {
                VStack(spacing: 0) {
                    Text(value, format: .percent.precision(.fractionLength(0)))
                        .font(.callout.weight(.semibold).monospacedDigit())
                        .contentTransition(.numericText())
                    Image(systemName: symbol).font(.caption2).foregroundStyle(.white.opacity(0.5))
                }
            }
            .frame(width: 54, height: 54)
            Text(title).font(.caption).foregroundStyle(.white.opacity(0.6))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(.white.opacity(0.06), in: .rect(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
    }
}
#endif
