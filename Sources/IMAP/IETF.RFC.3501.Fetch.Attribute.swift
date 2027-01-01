import IETF_RFC_3501
import IETF_RFC_9051

extension IETF.RFC.`3501`.Fetch.Attribute {

    init(_ attribute: IETF.RFC.`9051`.Fetch.Attribute) throws(IMAP.Error) {
        switch attribute {
        case .uid: self = .uid
        case .flags: self = .flags
        case .internalDate: self = .internalDate
        case .rfc822Size: self = .rfc822Size
        case .envelope: self = .envelope
        case .bodyStructure: self = .bodyStructure
        case .body(let section, let peek): self = .body(.init(section), peek: peek)
        case .binary, .binarySize: throw .unsupported("BINARY")
        }
    }
}
