public import IMAP

extension IMAP.Account {
    public struct Message: Sendable, Hashable {
        public var uid: UInt32

        public var internalDate: IETF.RFC.`3501`.Date.Time

        public var flags: [String]

        public var raw: [Byte]

        public init(uid: UInt32, internalDate: IETF.RFC.`3501`.Date.Time, flags: [String] = [], raw: [Byte]) {
            self.uid = uid
            self.internalDate = internalDate
            self.flags = flags
            self.raw = raw
        }
    }
}
