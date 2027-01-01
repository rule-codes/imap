import IETF_RFC_3501
import IETF_RFC_9051

extension IETF.RFC.`3501`.SequenceSet {

    init(_ set: IETF.RFC.`9051`.SequenceSet) {
        self.init(ranges: set.ranges.map { .init(lower: $0.lower, upper: $0.upper) })
    }
}
