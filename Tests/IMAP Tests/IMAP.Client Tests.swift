import Byte
import IETF_RFC_3501
import IMAP
import Synchronization
import Testing

@Suite
struct `IMAP.Client Tests` {

    final class Script: IMAP.Transport {

        // SAFETY: a Mutex, not an actor: these fields change together in one step with no await inside; no atomic holds them.
        let state: Mutex<(replies: [[Byte]], sent: [String], closed: Bool)>

        init(_ replies: [String]) {
            state = Mutex((replies: replies.map { [Byte](utf8: $0) }, sent: [], closed: false))
        }

        var sent: [String] { state.withLock { $0.sent } }

        var closed: Bool { state.withLock { $0.closed } }

        func send(_ bytes: [Byte]) async throws(IMAP.Error) {
            state.withLock { $0.sent.append(String(decoding: bytes.map(\.bitPattern), as: UTF8.self)) }
        }

        func receive() async throws(IMAP.Error) -> [Byte] {
            state.withLock { $0.replies.isEmpty ? [] : $0.replies.removeFirst() }
        }

        func close() async {
            state.withLock { $0.closed = true }
        }
    }

    @Suite
    struct Unit {

        @Test(.timeLimit(.minutes(1)))
        func `a session greets, logs in, searches and fetches`() async throws {
            let script = Script([
                "* OK [CAPABILITY IMAP4rev1] ready\r\n",
                "A1 OK logged in\r\n",
                "* 3 EXISTS\r\n* OK [UIDVALIDITY 7] ok\r\nA2 OK [READ-ONLY] done\r\n",
                "* SEARCH 4 9\r\nA3 OK",
                " done\r\n",
                "* 1 FETCH (UID 4 BODY[] {7}\r\nSubject",
                ")\r\nA4 OK done\r\n",
            ])
            let client = IMAP.Client(over: script)

            #expect(try await client.greeting().status == .ok)
            try await client.login(user: "me@example.com", password: "abcd-efgh")
            #expect(try await client.examine(.inbox).completion.code == .readOnly)
            #expect(try await client.search([.from("example.nl")]) == [4, 9])
            let fetched = try await client.fetch(IETF.RFC.`3501`.SequenceSet([4]), [.uid, .body(.whole, peek: true)])

            #expect(fetched.count == 1)
            #expect(fetched.first?.items == [.uid(4), .body(.whole, origin: nil, data: [Byte](utf8: "Subject"))])
            #expect(
                script.sent == [
                    "A1 LOGIN me@example.com abcd-efgh\r\n",
                    "A2 EXAMINE INBOX\r\n",
                    "A3 UID SEARCH FROM example.nl\r\n",
                    "A4 UID FETCH 4 (UID BODY.PEEK[])\r\n",
                ]
            )
        }

        @Test(.timeLimit(.minutes(1)))
        func `listing gives the mailboxes, and logging out closes the connection though the server says BYE`() async throws {
            let script = Script([
                "* LIST () \"/\" INBOX\r\n* 3 EXISTS\r\n* LIST (\\Noselect) \"/\" Archive\r\nA1 OK done\r\n",
                "* BYE closing\r\nA2 OK done\r\n",
            ])
            let client = IMAP.Client(over: script)

            #expect(try await client.list(reference: "", pattern: "*").map(\.mailbox.rawValue) == ["INBOX", "Archive"])
            await client.logout()

            #expect(script.sent == ["A1 LIST \"\" *\r\n", "A2 LOGOUT\r\n"])
            #expect(script.closed)
        }

        @Test(.timeLimit(.minutes(1)))
        func `a refused command never reaches the transport`() async {
            let script = Script([])
            let client = IMAP.Client(over: script, allowed: [.search])

            await #expect(throws: IMAP.Error.refused(.login)) {
                try await client.login(user: "u", password: "p")
            }
            #expect(script.sent.isEmpty)
        }

        @Test(.timeLimit(.minutes(1)))
        func `read only rejects non peek fetch before any bytes are sent`() async {
            let script = Script([])
            let client = IMAP.Client(over: script, access: .readOnly)
            await #expect(throws: IMAP.Error.refused(.fetch)) {
                _ = try await client.fetch(IETF.RFC.`3501`.SequenceSet([1]), [.body(.whole, peek: false)])
            }
            #expect(script.sent.isEmpty)
        }

        @Test(.timeLimit(.minutes(1)))
        func `server shutdown aborts an exchange`() async {
            let client = IMAP.Client(over: Script(["* BYE closing\r\n"]))
            await #expect(throws: IMAP.Error.failed(.init(status: .bye, code: nil, text: "closing"))) {
                _ = try await client.examine(.inbox)
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `a NO completion is an error`() async {
            let client = IMAP.Client(over: Script(["A1 NO [AUTHENTICATIONFAILED] wrong\r\n"]))

            await #expect(throws: IMAP.Error.failed(.init(status: .no, code: .other("AUTHENTICATIONFAILED"), text: "wrong"))) {
                try await client.login(user: "u", password: "p")
            }
        }
    }

    @Suite
    struct `Edge Case` {

        @Test(.timeLimit(.minutes(1)))
        func `a closed connection is an error`() async {
            let client = IMAP.Client(over: Script(["* OK ready\r\n"]))

            await #expect(throws: IMAP.Error.closed) {
                _ = try await client.greeting()
                try await client.login(user: "u", password: "p")
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `an unquotable value is refused before sending`() async {
            let script = Script([])
            let client = IMAP.Client(over: script)

            await #expect(throws: IMAP.Error.unquotable("café")) {
                _ = try await client.search([.subject("café")])
            }
            #expect(script.sent.isEmpty)
        }

        @Test(
            .timeLimit(.minutes(1)),
            arguments: [
                ("* OK [ALERT\r\n", "expected ] at 11"),
                ("* OK [UIDNEXT x] ready\r\n", "expected a number at 14"),
                ("* 1 FETCH (BODY[] x)\r\n", "expected a string at 19"),
            ]
        )
        func `an unreadable response says what was expected and where`(line: String, reason: String) async {
            await #expect(throws: IMAP.Error.malformed(reason)) {
                _ = try await IMAP.Client(over: Script([line])).greeting()
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `a BYE greeting is an error`() async {
            await #expect(throws: IMAP.Error.failed(.init(status: .bye, code: nil, text: "busy"))) {
                _ = try await IMAP.Client(over: Script(["* BYE busy\r\n"])).greeting()
            }
        }
    }
}
