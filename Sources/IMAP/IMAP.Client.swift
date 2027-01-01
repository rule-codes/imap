public import IETF_RFC_9051
public import Interface

extension IMAP {
    @Interface(inputConformances: ["Swift.Hashable", "Swift.Sendable"])
    public struct Client: Client.Interface, Sendable {
        public protocol Interface {
            func greeting() async throws(IMAP.Error) -> IETF.RFC.`9051`.Response.Condition

            func login(user: String, password: String) async throws(IMAP.Error)

            func list(reference: String, pattern: String) async throws(IMAP.Error) -> [IETF.RFC.`9051`.Response.List]

            func examine(_ mailbox: IETF.RFC.`9051`.Mailbox) async throws(IMAP.Error) -> IMAP.Reply

            func search(_ keys: [IETF.RFC.`9051`.Search.Key]) async throws(IMAP.Error) -> [UInt32]

            func fetch(
                _ uids: IETF.RFC.`9051`.SequenceSet,
                _ attributes: [IETF.RFC.`9051`.Fetch.Attribute]
            ) async throws(IMAP.Error) -> [(sequence: UInt32, items: [IETF.RFC.`9051`.Fetch.Item])]

            func logout() async
        }
    }
}

extension IMAP.Client {
    public init(
        over connection: some IMAP.Transport,
        allowed: Set<IETF.RFC.`9051`.Command.Kind> = Set(IETF.RFC.`9051`.Command.Kind.allCases),
        access: IMAP.Access = .full
    ) {
        let session = IMAP.Session(connection: connection, allowed: allowed, readOnly: access == .readOnly)
        self.init(
            greeting: { _ throws(IMAP.Error) in try await session.greeting() },
            login: { input throws(IMAP.Error) in try await session.login(user: input.user, password: input.password) },
            list: { input throws(IMAP.Error) in try await session.list(reference: input.reference, pattern: input.pattern) },
            examine: { input throws(IMAP.Error) in try await session.examine(input.mailbox) },
            search: { input throws(IMAP.Error) in try await session.search(input.keys) },
            fetch: { input throws(IMAP.Error) in try await session.fetch(input.uids, input.attributes) },
            logout: { _ in await session.logout() }
        )
    }
}
