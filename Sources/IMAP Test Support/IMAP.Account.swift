public import IETF_RFC_3501
public import IMAP

extension IMAP {
    public struct Account: Sendable, Hashable {
        public var user: String

        public var password: String

        public var greeting: IETF.RFC.`3501`.Response.Condition

        public var mailboxes: [IMAP.Account.Mailbox]

        public init(
            user: String,
            password: String,
            greeting: IETF.RFC.`3501`.Response.Condition = .init(status: .ok, code: nil, text: "ready"),
            mailboxes: [IMAP.Account.Mailbox]
        ) {
            self.user = user
            self.password = password
            self.greeting = greeting
            self.mailboxes = mailboxes
        }
    }
}
