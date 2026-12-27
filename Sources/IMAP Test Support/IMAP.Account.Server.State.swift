import IMAP

extension IMAP.Account.Server {
    struct State {
        var authenticated = false
        var examined: [IMAP.Account.Message]?
        var out = false
    }
}
