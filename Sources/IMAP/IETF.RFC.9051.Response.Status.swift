import IETF_RFC_3501
import IETF_RFC_9051

extension IETF.RFC.`9051`.Response.Status {

    init(_ status: IETF.RFC.`3501`.Response.Status) {
        switch status {
        case .ok: self = .ok
        case .no: self = .no
        case .bad: self = .bad
        case .preauth: self = .preauth
        case .bye: self = .bye
        }
    }
}
