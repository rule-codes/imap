import IETF_RFC_3501
import IETF_RFC_9051

extension IETF.RFC.`3501`.Date {

    init(_ date: IETF.RFC.`9051`.Date) {
        self.init(year: date.year, month: .init(clamping: date.month.rawValue), day: date.day)
    }
}
