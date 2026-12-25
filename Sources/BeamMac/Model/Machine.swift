import Foundation

/// What this Mac is, for the first choice of a profile and for reports.
struct Machine: Equatable, Sendable {
  var chip: String
  var memory: Int64

  static let current = Machine(chip: sysctl("machdep.cpu.brand_string"), memory: Int64(ProcessInfo.processInfo.physicalMemory))

  var memoryInGB: Int { Int((Double(memory) / 1_073_741_824).rounded()) }

  /// Only the starting point; nothing here is measured. The plain chips have the
  /// smallest GPUs, and BeamNG itself asks for 16 GB.
  var suggestedProfile: Profile {
    let isLarge = ["Pro", "Max", "Ultra"].contains { chip.hasSuffix(" \($0)") }
    return isLarge && memoryInGB >= 16 ? .balanced : .smooth
  }

  private static func sysctl(_ name: String) -> String {
    var size = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "" }
    var buffer = [UInt8](repeating: 0, count: size)
    guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return "" }
    return String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
  }
}
