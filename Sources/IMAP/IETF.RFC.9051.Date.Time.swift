import IETF_RFC_3501
import IETF_RFC_9051

extension IETF.RFC.`9051`.Date.Time {

    init(_ time: IETF.RFC.`3501`.Date.Time) {
        self.init(
            date: .init(year: time.date.year, month: .init(clamping: time.date.month.rawValue), day: time.date.day),
            hour: time.hour,
            minute: time.minute,
            second: time.second,
            zone: time.zone
        )
    }
}
