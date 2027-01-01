import IETF_RFC_3501
import IETF_RFC_9051

extension IETF.RFC.`3501`.Search.Key {

    init(_ key: IETF.RFC.`9051`.Search.Key) throws(IMAP.Error) {
        switch key {
        case .all: self = .all
        case .from(let value): self = .from(value)
        case .to(let value): self = .to(value)
        case .subject(let value): self = .subject(value)
        case .body(let value): self = .body(value)
        case .text(let value): self = .text(value)
        case .header(let name, let value): self = .header(name, value)
        case .since(let date): self = .since(.init(date))
        case .before(let date): self = .before(.init(date))
        case .on(let date): self = .on(.init(date))
        case .uid(let set): self = .uid(.init(set))

        case .larger(let size):
            guard let size = UInt32(exactly: size) else { throw .unsupported("LARGER above 32 bits") }
            self = .larger(size)

        case .smaller(let size):
            guard let size = UInt32(exactly: size) else { throw .unsupported("SMALLER above 32 bits") }
            self = .smaller(size)

        case .not(let inner): self = .not(try .init(inner))
        case .or(let left, let right): self = .or(try .init(left), try .init(right))
        case .and(let keys): self = .and(try keys.map { (key: IETF.RFC.`9051`.Search.Key) throws(IMAP.Error) in try .init(key) })
        }
    }
}
