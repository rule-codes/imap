import IMAP

extension IMAP.Account.Server {
    struct State {
        var authenticated = false
        var examined: Int?
        var out = false
    }
}
