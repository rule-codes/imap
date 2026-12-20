import Byte
import IETF_RFC_3501
import IMAP
import IMAP_Test_Support
import Interface
import Interface_Test_Support
import Testing

@Suite
struct `IMAP.Client.holding Tests` {

    static func message(_ uid: UInt32, _ date: String, from: String, subject: String, body: String = "Hello.") -> IMAP.Account.Message {
        let raw = "Message-ID: <\(uid)@example.com>\r\nFrom: \(from)\r\nSubject: \(subject)\r\n folded\r\nTo: me@example.com\r\n\r\n\(body)\r\n"
        guard let time = IETF.RFC.`3501`.Date.Time(parsing: date) else { preconditionFailure("invalid date-time \(date)") }
        return IMAP.Account.Message(uid: uid, internalDate: time, raw: [Byte](utf8: raw))
    }

    static let account = IMAP.Account(
        user: "me@example.com",
        password: "secret",
        mailboxes: [
            IMAP.Account.Mailbox(
                "INBOX",
                messages: [
                    message(3, "16-Oct-2026 08:00:00 +0200", from: "Shop <orders@shop.example>", subject: "Order"),
                    message(5, " 8-Oct-2026 23:30:00 -0100", from: "Bank <info@bank.example>", subject: "Statement", body: "Your invoice"),
                ]
            ),
            IMAP.Account.Mailbox("Archive/2026"),
            IMAP.Account.Mailbox("[Gmail]", attributes: ["\\Noselect"]),
        ]
    )

    static func client() async throws -> IMAP.Client {
        let client = IMAP.Client.holding(account)
        _ = try await client.greeting()
        try await client.login(user: "me@example.com", password: "secret")
        return client
    }

    @Suite
    struct Unit {

        @Test(.timeLimit(.minutes(1)))
        func `a session greets, logs in, lists, examines, searches and fetches`() async throws {
            let client = try await `IMAP.Client.holding Tests`.client()

            #expect(try await client.list(reference: "", pattern: "*").map(\.mailbox.rawValue) == ["INBOX", "Archive/2026", "[Gmail]"])
            #expect(try await client.examine(.inbox).completion.code == .readOnly)
            #expect(try await client.search([.from("shop.example")]) == [3])
            #expect(try await client.search([.or(.subject("FOLDED"), .text("invoice"))]) == [3, 5])
            #expect(try await client.search([.since(.init(year: 2026, month: .october, day: 9))]) == [3])
            #expect(try await client.search([.header("Message-ID", "<5@example.com>")]) == [5])

            let fetched = try await client.fetch(IETF.RFC.`3501`.SequenceSet([5]), [.internalDate, .body(.headerFields(["SUBJECT"]), peek: true)])
            #expect(fetched.map(\.sequence) == [2])
            #expect(
                fetched.first?.items == [
                    .uid(5),
                    .internalDate(IETF.RFC.`3501`.Date.Time(parsing: " 8-Oct-2026 23:30:00 -0100")!),
                    .body(.headerFields(["SUBJECT"]), origin: nil, data: [Byte](utf8: "Subject: Statement\r\n folded\r\n\r\n")),
                ]
            )
            #expect(try await client.fetch(.all, [.uid]).map(\.items) == [[.uid(3)], [.uid(5)]])
        }

        @Test(.timeLimit(.minutes(1)))
        func `a recording of the in-memory client names each call`() async throws {
            let recording = Interface.Recording<IMAP.Client.Call>()
            let client = IMAP.Client(answering: Interface.Recorded(.holding(`IMAP.Client.holding Tests`.account), in: recording))

            _ = try await client.greeting()
            try await client.login(user: "me@example.com", password: "secret")
            _ = try await client.examine(.inbox)
            await client.logout()

            #expect(recording.calls == [.greeting(), .login(user: "me@example.com", password: "secret"), .examine(.inbox), .logout()])
        }
    }

    @Suite
    struct `Edge Case` {

        @Test(.timeLimit(.minutes(1)))
        func `wrong credentials are refused`() async throws {
            let client = IMAP.Client.holding(`IMAP.Client.holding Tests`.account)

            await #expect(throws: IMAP.Error.failed(.init(status: .no, code: .other("AUTHENTICATIONFAILED"), text: "invalid credentials"))) {
                try await client.login(user: "me@example.com", password: "wrong")
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `a read before login is refused`() async {
            let client = IMAP.Client.holding(`IMAP.Client.holding Tests`.account)

            await #expect(throws: IMAP.Error.failed(.init(status: .bad, code: nil, text: "not authenticated"))) {
                _ = try await client.list(reference: "", pattern: "*")
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `a search before examine is refused`() async throws {
            let client = try await `IMAP.Client.holding Tests`.client()

            await #expect(throws: IMAP.Error.failed(.init(status: .bad, code: nil, text: "no mailbox examined"))) {
                _ = try await client.search([.all])
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `a mailbox that cannot be selected is not examined`() async throws {
            let client = try await `IMAP.Client.holding Tests`.client()

            await #expect(throws: IMAP.Error.failed(.init(status: .no, code: nil, text: "no such mailbox"))) {
                _ = try await client.examine(IETF.RFC.`3501`.Mailbox(rawValue: "[Gmail]"))
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `percent does not match across the delimiter`() async throws {
            let client = try await `IMAP.Client.holding Tests`.client()

            #expect(try await client.list(reference: "", pattern: "%").map(\.mailbox.rawValue) == ["INBOX", "[Gmail]"])
            #expect(try await client.list(reference: "Archive/", pattern: "%").map(\.mailbox.rawValue) == ["Archive/2026"])
        }

        @Test(.timeLimit(.minutes(1)))
        func `an unquotable value is refused as the live client refuses it`() async throws {
            let client = try await `IMAP.Client.holding Tests`.client()
            _ = try await client.examine(.inbox)

            await #expect(throws: IMAP.Error.unquotable("café")) {
                _ = try await client.search([.subject("café")])
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `a greeting of BYE is an error`() async {
            var account = `IMAP.Client.holding Tests`.account
            account.greeting = .init(status: .bye, code: nil, text: "go away")

            await #expect(throws: IMAP.Error.failed(.init(status: .bye, code: nil, text: "go away"))) {
                _ = try await IMAP.Client.holding(account).greeting()
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `a call after logout finds the connection closed`() async throws {
            let client = try await `IMAP.Client.holding Tests`.client()
            await client.logout()

            await #expect(throws: IMAP.Error.closed) {
                _ = try await client.examine(.inbox)
            }
        }
    }
}
