public import IETF_RFC_9051

extension IMAP {

    @frozen public struct Reply: Hashable {

        public let data: [IETF.RFC.`9051`.Response.Data]

        public let completion: IETF.RFC.`9051`.Response.Condition

        public init(data: [IETF.RFC.`9051`.Response.Data], completion: IETF.RFC.`9051`.Response.Condition) {
            self.data = data
            self.completion = completion
        }
    }
}
