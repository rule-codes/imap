public import IETF_RFC_3501

extension IMAP {

    @frozen public struct Reply: Sendable, Hashable {

        public let data: [IETF.RFC.`3501`.Response.Data]

        public let completion: IETF.RFC.`3501`.Response.Condition

        public init(data: [IETF.RFC.`3501`.Response.Data], completion: IETF.RFC.`3501`.Response.Condition) {
            self.data = data
            self.completion = completion
        }
    }
}
