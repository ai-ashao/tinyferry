import Darwin
import Foundation

enum LocalNetworkAddress {
    static func preferredIPv4Address() -> String? {
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0, let first = interfaces else { return nil }
        defer { freeifaddrs(interfaces) }

        var fallback: String?
        var current: UnsafeMutablePointer<ifaddrs>? = first
        while let interface = current {
            defer { current = interface.pointee.ifa_next }
            let address = interface.pointee.ifa_addr.pointee
            guard address.sa_family == UInt8(AF_INET) else { continue }

            let flags = Int32(interface.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 else { continue }

            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            var copy = address
            let result = getnameinfo(
                &copy,
                socklen_t(address.sa_len),
                &host,
                socklen_t(host.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            guard result == 0 else { continue }
            let length = host.firstIndex(of: 0) ?? host.endIndex
            let value = String(decoding: host[..<length].map(UInt8.init(bitPattern:)), as: UTF8.self)
            let name = String(cString: interface.pointee.ifa_name)
            if name == "en0" { return value }
            fallback = fallback ?? value
        }
        return fallback
    }
}
