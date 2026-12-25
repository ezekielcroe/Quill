import Foundation

/// An address other devices on the same network can reach this one at.
struct LocalAddress: Hashable, Identifiable {
    let interface: String
    let host: String

    var id: String { interface + host }

    /// A network this device provides, rather than one it joined.
    private var isShared: Bool { interface.hasPrefix("bridge") }

    var name: String {
        #if os(iOS)
        isShared ? "Personal Hotspot (\(host))" : "Wi-Fi (\(host))"
        #else
        // On a Mac these also belong to virtual machines.
        isShared ? "Shared from this Mac (\(host))" : host
        #endif
    }

    /// Wi-Fi, Ethernet and hotspot addresses. `preferred` lists interfaces
    /// in the order the system would use them.
    static func current(preferred: [String] = []) -> [LocalAddress] {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return [] }
        defer { freeifaddrs(first) }

        var addresses: [LocalAddress] = []
        for entry in sequence(first: first, next: { $0?.pointee.ifa_next }).compactMap({ $0?.pointee }) {
            let name = String(cString: entry.ifa_name)
            let isRunning = Int32(entry.ifa_flags) & (IFF_UP | IFF_RUNNING | IFF_LOOPBACK) == (IFF_UP | IFF_RUNNING)
            guard isRunning, name.hasPrefix("en") || name.hasPrefix("bridge"),
                  let address = entry.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count),
                              nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let text = String(cString: host)
            // Self-assigned addresses mean the interface has no network.
            if !text.hasPrefix("169.254.") { addresses.append(LocalAddress(interface: name, host: text)) }
        }
        return ranked(addresses, preferred: preferred)
    }

    /// Best first: the system's own order, then Wi-Fi and Ethernet ahead of
    /// hotspots and virtual machines.
    static func ranked(_ addresses: [LocalAddress], preferred: [String]) -> [LocalAddress] {
        func rank(_ address: LocalAddress) -> (Int, Int, String) {
            (preferred.firstIndex(of: address.interface) ?? preferred.count,
             address.isShared ? 1 : 0,
             address.interface)
        }
        return addresses.sorted { rank($0) < rank($1) }
    }
}
