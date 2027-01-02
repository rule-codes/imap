import Byte
import IETF_RFC_9051
import IMAP
import IMAP_Test_Support
import Standard_Library_Extensions_Test_Support
import Synchronization
import Testing

@Suite
struct `IMAP.Client Tests` {

    static let greeting = "* OK [CAPABILITY IMAP4rev1 IMAP4rev2] ready\r\n"
    static let login = "A1 OK [CAPABILITY IMAP4rev1 IMAP4rev2 BINARY] logged in\r\n"
    static let enabled = "* ENABLED IMAP4rev2\r\nA2 OK enabled\r\n"

    static func session(_ replies: [String]) async throws -> (client: IMAP.Client, script: IMAP.Script) {
        let script = IMAP.Script([greeting, login, enabled] + replies)
        let client = IMAP.Client(over: script)
        _ = try await client.greeting()
        try await client.login(user: "u", password: "p")
        return (client, script)
    }

    final class Reentrant: IMAP.Transport {

        // SAFETY: a Mutex, not an actor: each access is one synchronous step with no await inside; no atomic holds these fields.
        let state: Mutex<(client: IMAP.Client?, replies: [[Byte]], errors: [IMAP.Error])>

        init(_ replies: [String]) {
            state = Mutex((client: nil, replies: replies.map { [Byte](utf8: $0) }, errors: []))
        }

        func send(_ bytes: [Byte]) async throws(IMAP.Error) {}

        func receive() async throws(IMAP.Error) -> [Byte] {
            if let client = state.withLock({ $0.client }) {
                do throws(IMAP.Error) {
                    _ = try await client.greeting()
                } catch {
                    state.withLock { $0.errors.append(error) }
                }
                do throws(IMAP.Error) {
                    try await client.login(user: "u", password: "p")
                } catch {
                    state.withLock { $0.errors.append(error) }
                }
            }
            return state.withLock { $0.replies.isEmpty ? [] : $0.replies.removeFirst() }
        }

        func close() async {}
    }

    @Suite
    struct Unit {

        @Test(.hang)
        func `a server that offers IMAP4rev2 has it enabled and answers a search with ESEARCH`() async throws {
            let (client, script) = try await `IMAP.Client Tests`.session([
                "* LIST () \"/\" \"Entwürfe\"\r\nA3 OK done\r\n",
                "A4 OK [READ-ONLY] done\r\n",
                "* ESEARCH (TAG \"A5\") UID ALL 4:6,9\r\nA5 OK done\r\n",
                "* ESEARCH (TAG \"A6\") UID\r\nA6 OK done\r\n",
            ])

            #expect(try await client.list(reference: "", pattern: "*").map(\.mailbox.rawValue) == ["Entwürfe"])
            _ = try await client.examine(.inbox)
            #expect(try await client.search([.from("example.nl")]) == [4, 5, 6, 9])
            #expect(try await client.search([.all]).isEmpty)
            #expect(
                script.sent == [
                    "A1 LOGIN u p\r\n",
                    "A2 ENABLE IMAP4rev2\r\n",
                    "A3 LIST \"\" *\r\n",
                    "A4 EXAMINE INBOX\r\n",
                    "A5 UID SEARCH RETURN (ALL) FROM example.nl\r\n",
                    "A6 UID SEARCH RETURN (ALL) ALL\r\n",
                ]
            )
        }

        @Test(.hang)
        func `a BINARY part is fetched`() async throws {
            let (client, script) = try await `IMAP.Client Tests`.session(["* 1 FETCH (UID 4 BINARY[1] {3}\r\nabc)\r\nA3 OK done\r\n"])

            let fetched = try await client.fetch(IETF.RFC.`9051`.SequenceSet([4]), [.uid, .binary(part: [1], peek: true)])

            #expect(fetched.first?.items == [.uid(4), .binary(part: [1], origin: nil, data: [Byte](utf8: "abc"))])
            #expect(script.sent.last == "A3 UID FETCH 4 (UID BINARY.PEEK[1])\r\n")
        }

        @Test(.hang)
        func `the capabilities are asked for when the login does not state them`() async throws {
            let script = IMAP.Script([
                "* OK ready\r\n",
                "A1 OK logged in\r\n",
                "* CAPABILITY IMAP4rev1 IMAP4rev2\r\nA2 OK done\r\n",
                "* ENABLED IMAP4rev2\r\nA3 OK enabled\r\n",
            ])
            let client = IMAP.Client(over: script)
            _ = try await client.greeting()
            try await client.login(user: "u", password: "p")

            #expect(script.sent == ["A1 LOGIN u p\r\n", "A2 CAPABILITY\r\n", "A3 ENABLE IMAP4rev2\r\n"])
        }

        @Test(.hang)
        func `a PREAUTH greeting is enough to enable`() async throws {
            let script = IMAP.Script([
                "* PREAUTH [CAPABILITY IMAP4rev1 IMAP4rev2] welcome\r\n",
                "* ENABLED IMAP4rev2\r\nA1 OK enabled\r\n",
            ])

            _ = try await IMAP.Client(over: script).greeting()

            #expect(script.sent == ["A1 ENABLE IMAP4rev2\r\n"])
        }

        @Test(.hang)
        func `a server that offers only IMAP4rev2 is read as IMAP4rev2`() async throws {
            let script = IMAP.Script([
                "* OK ready\r\n",
                "A1 OK [CAPABILITY IMAP4rev2] logged in\r\n",
                "A2 OK enabled\r\n",
                "* ESEARCH (TAG \"A3\") UID ALL 7\r\nA3 OK done\r\n",
            ])
            let client = IMAP.Client(over: script)
            _ = try await client.greeting()
            try await client.login(user: "u", password: "p")

            #expect(try await client.search([.all]) == [7])
        }

        @Test(.hang)
        func `a session greets, logs in, searches and fetches`() async throws {
            let script = IMAP.Script([
                "* OK [CAPABILITY IMAP4rev1] ready\r\n",
                "A1 OK [CAPABILITY IMAP4rev1] logged in\r\n",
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
            let fetched = try await client.fetch(IETF.RFC.`9051`.SequenceSet([4]), [.uid, .body(.whole, peek: true)])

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

        @Test(.hang)
        func `listing gives the mailboxes, and logging out closes the connection though the server says BYE`() async throws {
            let script = IMAP.Script([
                "* LIST () \"/\" INBOX\r\n* 3 EXISTS\r\n* LIST (\\Noselect) \"/\" Archive\r\nA1 OK done\r\n",
                "* BYE closing\r\nA2 OK done\r\n",
            ])
            let client = IMAP.Client(over: script)

            #expect(try await client.list(reference: "", pattern: "*").map(\.mailbox.rawValue) == ["INBOX", "Archive"])
            await client.logout()

            #expect(script.sent == ["A1 LIST \"\" *\r\n", "A2 LOGOUT\r\n"])
            #expect(script.closed)
        }

        @Test(.hang)
        func `a refused command never reaches the transport`() async {
            let script = IMAP.Script([])
            let client = IMAP.Client(over: script, allowed: [.search])

            await #expect(throws: IMAP.Error.refused(.login)) {
                try await client.login(user: "u", password: "p")
            }
            #expect(script.sent.isEmpty)
        }

        @Test(.hang)
        func `read only rejects non peek fetch before any bytes are sent`() async {
            let script = IMAP.Script([])
            let client = IMAP.Client(over: script, access: .readOnly)
            await #expect(throws: IMAP.Error.refused(.fetch)) {
                _ = try await client.fetch(IETF.RFC.`9051`.SequenceSet([1]), [.body(.whole, peek: false)])
            }
            #expect(script.sent.isEmpty)
        }

        @Test(.hang)
        func `server shutdown aborts an exchange`() async {
            let client = IMAP.Client(over: IMAP.Script(["* BYE closing\r\n"]))
            await #expect(throws: IMAP.Error.failed(.init(status: .bye, code: nil, text: "closing"))) {
                _ = try await client.examine(.inbox)
            }
        }

        @Test(.hang)
        func `a NO completion is an error`() async {
            let client = IMAP.Client(over: IMAP.Script(["A1 NO [AUTHENTICATIONFAILED] wrong\r\n"]))

            await #expect(throws: IMAP.Error.failed(.init(status: .no, code: .authenticationFailed, text: "wrong"))) {
                try await client.login(user: "u", password: "p")
            }
        }
        @Test(.hang)
        func `a greeting of PREAUTH is accepted`() async throws {
            #expect(try await IMAP.Client(over: IMAP.Script(["* PREAUTH [CAPABILITY IMAP4rev1] hello\r\n"])).greeting() == .init(status: .preauth, code: .capability(["IMAP4rev1"]), text: "hello"))
        }

        @Test(.hang)
        func `read only lets a fetch that peeks and other commands through`() async throws {
            let script = IMAP.Script(["A1 OK done\r\n", "A2 OK done\r\n"])
            let client = IMAP.Client(over: script, access: .readOnly)

            _ = try await client.fetch(IETF.RFC.`9051`.SequenceSet([1]), [.uid, .body(.whole, peek: true)])
            _ = try await client.search([.all])

            #expect(script.sent == ["A1 UID FETCH 1 (UID BODY.PEEK[])\r\n", "A2 UID SEARCH ALL\r\n"])
        }

        @Test(.hang)
        func `a search and a fetch leave out data that answers something else`() async throws {
            let client = IMAP.Client(
                over: IMAP.Script([
                    "* 3 EXISTS\r\n* SEARCH 4\r\n* SEARCH 9\r\nA1 OK done\r\n",
                    "* 3 EXISTS\r\n* 2 FETCH (UID 4)\r\nA2 OK done\r\n",
                ])
            )

            #expect(try await client.search([.all]) == [4, 9])
            let fetched = try await client.fetch(IETF.RFC.`9051`.SequenceSet([4]), [.uid])
            #expect(fetched.map(\.sequence) == [2])
            #expect(fetched.map(\.items) == [[.uid(4)]])
        }
    }

    @Suite
    struct `Edge Case` {

        @Test(.hang)
        func `an IMAP4rev1 server's date of arrival is read as IMAP4rev2's`() async throws {
            let client = IMAP.Client(
                over: IMAP.Script([
                    "* OK ready\r\n",
                    "A1 OK [CAPABILITY IMAP4rev1] logged in\r\n",
                    "* 1 FETCH (UID 4 INTERNALDATE \" 8-Oct-2026 23:30:00 -0100\")\r\nA2 OK done\r\n",
                ])
            )
            _ = try await client.greeting()
            try await client.login(user: "u", password: "p")

            let fetched = try await client.fetch(IETF.RFC.`9051`.SequenceSet([4]), [.uid, .internalDate])

            let time = try #require(IETF.RFC.`9051`.Date.Time(parsing: " 8-Oct-2026 23:30:00 -0100"))
            #expect(fetched.first?.items == [.uid(4), .internalDate(time)])
        }

        @Test(.hang)
        func `a server that refuses ENABLE is read as IMAP4rev1`() async throws {
            let script = IMAP.Script([
                `IMAP.Client Tests`.greeting,
                `IMAP.Client Tests`.login,
                "A2 NO not now\r\n",
                "* SEARCH 4 9\r\nA3 OK done\r\n",
            ])
            let client = IMAP.Client(over: script)
            _ = try await client.greeting()
            try await client.login(user: "u", password: "p")

            #expect(try await client.search([.all]) == [4, 9])
            #expect(script.sent.last == "A3 UID SEARCH ALL\r\n")
        }

        @Test(.hang)
        func `an IMAP4rev1 server is not asked for BINARY`() async throws {
            let script = IMAP.Script(["* OK ready\r\n", "A1 OK [CAPABILITY IMAP4rev1] logged in\r\n"])
            let client = IMAP.Client(over: script)
            _ = try await client.greeting()
            try await client.login(user: "u", password: "p")

            await #expect(throws: IMAP.Error.unsupported("BINARY")) {
                _ = try await client.fetch(IETF.RFC.`9051`.SequenceSet([4]), [.binary(part: [1], peek: true)])
            }
            #expect(script.sent == ["A1 LOGIN u p\r\n"])
        }

        @Test(.hang)
        func `read only rejects a non peek BINARY fetch`() async {
            let script = IMAP.Script([])
            let client = IMAP.Client(over: script, access: .readOnly)

            await #expect(throws: IMAP.Error.refused(.fetch)) {
                _ = try await client.fetch(IETF.RFC.`9051`.SequenceSet([1]), [.binary(part: [1], peek: false)])
            }
            #expect(script.sent.isEmpty)
        }

        @Test(.hang)
        func `a search result larger than any mailbox read here is refused`() async throws {
            let (client, _) = try await `IMAP.Client Tests`.session(["* ESEARCH (TAG \"A3\") UID ALL 1:4294967295\r\nA3 OK done\r\n"])

            await #expect(throws: IMAP.Error.malformed("a search result of more than 16777216 messages")) {
                _ = try await client.search([.all])
            }
        }

        @Test(.hang)
        func `a closed connection is an error`() async {
            let client = IMAP.Client(over: IMAP.Script(["* OK ready\r\n"]))

            await #expect(throws: IMAP.Error.closed) {
                _ = try await client.greeting()
                try await client.login(user: "u", password: "p")
            }
        }

        @Test(.hang)
        func `an unquotable value is refused before sending`() async {
            let script = IMAP.Script([])
            let client = IMAP.Client(over: script)

            await #expect(throws: IMAP.Error.unquotable("café")) {
                _ = try await client.search([.subject("café")])
            }
            #expect(script.sent.isEmpty)
        }

        @Test(
            .hang,
            arguments: [
                ("* OK [ALERT\r\n", "expected ] at 11"),
                ("* OK [UIDNEXT x] ready\r\n", "expected a number at 14"),
                ("* 1 FETCH (BODY[] x)\r\n", "expected a string at 19"),
                ("A1 HELLO\r\n", "unknown status HELLO"),
            ]
        )
        func `an unreadable response says what was expected and where`(line: String, reason: String) async {
            await #expect(throws: IMAP.Error.malformed(reason)) {
                _ = try await IMAP.Client(over: IMAP.Script([line])).greeting()
            }
        }

        @Test(.hang)
        func `a BYE greeting is an error`() async {
            await #expect(throws: IMAP.Error.failed(.init(status: .bye, code: nil, text: "busy"))) {
                _ = try await IMAP.Client(over: IMAP.Script(["* BYE busy\r\n"])).greeting()
            }
        }

        @Test(.hang)
        func `a call during another call is refused, and the first goes on`() async throws {
            let transport = Reentrant(["* OK ready\r\n", "A1 OK done\r\n"])
            let client = IMAP.Client(over: transport)
            transport.state.withLock { $0.client = client }

            #expect(try await client.greeting().status == .ok)
            _ = try await client.search([.all])

            #expect(transport.state.withLock { $0.errors } == [.busy, .busy, .busy, .busy])
            transport.state.withLock { $0.client = nil }
        }

        @Test(.hang)
        func `a server that shuts down during an exchange has its connection closed`() async {
            let script = IMAP.Script(["* BYE closing\r\n"])

            await #expect(throws: IMAP.Error.failed(.init(status: .bye, code: nil, text: "closing"))) {
                _ = try await IMAP.Client(over: script).examine(.inbox)
            }
            #expect(script.closed)
        }

        @Test(.hang)
        func `logging out closes the connection when the server does not answer`() async {
            let script = IMAP.Script([])

            await IMAP.Client(over: script).logout()

            #expect(script.closed)
        }

        @Test(.hang, arguments: ["A2 OK done\r\n", "+ go on\r\n"])
        func `an answer to no command that was sent is malformed`(line: String) async {
            await #expect(throws: IMAP.Error.malformed("unexpected response while waiting for A1")) {
                _ = try await IMAP.Client(over: IMAP.Script([line])).examine(.inbox)
            }
        }

        @Test(.hang)
        func `a first response that is no greeting is malformed`() async {
            await #expect(throws: IMAP.Error.malformed("expected a greeting")) {
                _ = try await IMAP.Client(over: IMAP.Script(["* 3 EXISTS\r\n"])).greeting()
            }
        }
    }
}
