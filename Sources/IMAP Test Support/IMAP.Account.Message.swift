public import Byte
public import IMAP

extension IMAP.Account {
    public struct Message: Sendable, Hashable {
        public var uid: UInt32

        public var internalDate: String

        public var flags: [String]

        public var raw: [Byte]

        public init(uid: UInt32, internalDate: String, flags: [String] = [], raw: [Byte]) {
            self.uid = uid
            self.internalDate = internalDate
            self.flags = flags
            self.raw = raw
        }
    }
}
