public import IMAP

extension IMAP.Account {
    public struct Mailbox: Sendable, Hashable {
        public var name: String

        public var attributes: [String]

        public var messages: [IMAP.Account.Message]

        public init(_ name: String, attributes: [String] = [], messages: [IMAP.Account.Message] = []) {
            self.name = name
            self.attributes = attributes
            self.messages = messages
        }
    }
}
