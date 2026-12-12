# imap

Use this package when you want to read mail from an IMAP server: log in, list and examine mailboxes, search, and fetch messages. `IMAP.Client` is an `@Interface` with the operations `greeting`, `login`, `list`, `examine`, `search`, `fetch` and `logout`. The live client is `IMAP.Client(over: connection)`, given a transport. On Apple platforms use `IMAP.Network.Connection` from the `IMAP Network Foundation Integration` product, with the trait `Network` on. Elsewhere, write your own `IMAP.Transport`. `IMAP Test Support` holds `IMAP.Client.holding(_:)`, an in-memory server that holds one `IMAP.Account`. If you only need the IMAP4rev1 commands and responses as values, without a session, use ietf-rfc-3501.

## Laws

- The live client sends each call as one command. Commands are tagged `A1`, `A2` and so on, counting up for the life of the client.
- `IMAP.Client.search(_:)` and `IMAP.Client.fetch(_:_:)` always send the UID forms, so the numbers they take and return are UIDs.
- A live client handles one exchange at a time. A command started while another is waiting for its reply throws `IMAP.Error.busy` at once. It doesn't queue.
- A command whose kind isn't in the live client's `allowed` is refused before any bytes are sent. By default every kind is allowed.
- With the live client's `readOnly` set, a fetch of a body section without peek is refused before any bytes are sent, because it would mark the message as seen.
- A value that can't be sent as an IMAP quoted string, such as text with non-ASCII characters, is refused before any bytes are sent.
- A completion other than OK throws, carrying the server's status, response code and text. This covers NO and BAD.
- An untagged BYE during any command except LOGOUT closes the connection and throws. `IMAP.Client.greeting()` accepts OK and PREAUTH and throws on BYE.
- A tagged reply with someone else's tag, or a continuation request, is a malformed response.
- A transport that returns no bytes means the server closed the connection.
- Replies may arrive split across reads at any point, including inside a literal.
- `IMAP.Client.logout()` ignores any error from the server and always closes the connection.
- `IMAP.Network.Connection` always uses TLS and connects to port 993 by default. Connecting, sending and receiving each give up after 60 seconds by cancelling the connection. A network that is waiting, for example because the host is unreachable, fails at once instead of retrying.
- `IMAP.Client.holding(_:)` answers as a server that holds the account, and never changes it. It refuses a value the live client cannot send, with `IMAP.Error.unquotable`. A read before login, or a search or fetch before an examine, fails with BAD. Wrong credentials fail with NO. A greeting other than OK or PREAUTH throws, and every call after logout throws `IMAP.Error.closed`.
- In memory, a search matches a header field by its unfolded value and the text by its bytes, without regard to case; dates compare by the day of the internal date. A UID fetch always gives the UID. A header-fields section holds the matching fields and an empty line. ENVELOPE and BODYSTRUCTURE are not held and fail with BAD. A LIST pattern's `*` matches any text and `%` any text without the delimiter `/`.
