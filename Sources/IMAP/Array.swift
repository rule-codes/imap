import IETF_RFC_9051

extension [UInt32] {

    init(expanding set: IETF.RFC.`9051`.SequenceSet, atMost limit: Int) throws(IMAP.Error) {
        self.init()
        for range in set.ranges {
            guard let upper = range.upper else { throw .malformed("an open range in a search result") }
            let bounds = Swift.min(range.lower, upper)...Swift.max(range.lower, upper)
            guard bounds.count <= limit - count else { throw .malformed("a search result of more than \(limit) messages") }
            append(contentsOf: bounds)
        }
    }
}
