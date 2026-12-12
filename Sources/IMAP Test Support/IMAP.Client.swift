public import IMAP

extension IMAP.Client {
    public static func holding(_ account: IMAP.Account) -> Self {
        let server = IMAP.Account.Server(account)
        return Self(
            greeting: { _ throws(IMAP.Error) in try server.greeting() },
            login: { input throws(IMAP.Error) in try server.login(user: input.user, password: input.password) },
            list: { input throws(IMAP.Error) in try server.list(reference: input.reference, pattern: input.pattern) },
            examine: { input throws(IMAP.Error) in try server.examine(input.mailbox) },
            search: { input throws(IMAP.Error) in try server.search(input.keys) },
            fetch: { input throws(IMAP.Error) in try server.fetch(input.uids, input.attributes) },
            logout: { _ in server.logout() }
        )
    }
}
