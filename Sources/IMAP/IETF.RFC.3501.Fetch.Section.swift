import IETF_RFC_3501
import IETF_RFC_9051

extension IETF.RFC.`3501`.Fetch.Section {

    init(_ section: IETF.RFC.`9051`.Fetch.Section) {
        switch section {
        case .whole: self = .whole
        case .header: self = .header
        case .headerFields(let names): self = .headerFields(names)
        case .text: self = .text
        }
    }
}
