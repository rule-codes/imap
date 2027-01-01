import IETF_RFC_3501
import IETF_RFC_9051

extension IETF.RFC.`9051`.Fetch.Item {

    init(_ item: IETF.RFC.`3501`.Fetch.Item) {
        switch item {
        case .uid(let uid): self = .uid(uid)
        case .flags(let flags): self = .flags(flags)
        case .internalDate(let time): self = .internalDate(.init(time))
        case .rfc822Size(let size): self = .rfc822Size(UInt64(size))
        case .body(let section, let origin, let data): self = .body(.init(section), origin: origin, data: data)
        case .other(let name, let value): self = .other(name, value)
        }
    }
}
