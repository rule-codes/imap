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
        @Test(
            .timeLimit(.minutes(1)),
            arguments: [
                (.all, [3, 5]),
                (.from("SHOP"), [3]),
                (.to("me@example.com"), [3, 5]),
                (.to("shop"), []),
                (.subject("statement"), [5]),
                (.header("subject", ""), [3, 5]),
                (.header("Cc", ""), []),
                (.body("INVOICE"), [5]),
                (.body("Statement"), []),
                (.text("Statement"), [5]),
                (.since(.init(year: 2026, month: .october, day: 16)), [3]),
                (.since(.init(year: 2026, month: .september, day: 30)), [3, 5]),
                (.since(.init(year: 2025, month: .december, day: 31)), [3, 5]),
                (.before(.init(year: 2026, month: .october, day: 16)), [5]),
                (.before(.init(year: 2026, month: .november, day: 1)), [3, 5]),
                (.on(.init(year: 2026, month: .october, day: 8)), [5]),
                (.uid(.init([5])), [5]),
                (.uid(.init(ranges: [.init(lower: 3, upper: 4)])), [3]),
                (.uid(.init(ranges: [.init(lower: 4, upper: 3)])), [3]),
                (.uid(.init(ranges: [.init(lower: 9, upper: nil)])), [5]),
                (.not(.uid(.init([5]))), [3]),
                (.or(.from("shop"), .from("bank")), [3, 5]),
                (.and([.from("shop"), .subject("Statement")]), []),
            ] as [(IETF.RFC.`3501`.Search.Key, [UInt32])]
        )
        func `a search key finds the messages it describes`(key: IETF.RFC.`3501`.Search.Key, uids: [UInt32]) async throws {
            let client = try await `IMAP.Client.holding Tests`.client()
            _ = try await client.examine(.inbox)

            #expect(try await client.search([key]) == uids)
        }

        @Test(.timeLimit(.minutes(1)))
        func `several search keys must all hold`() async throws {
            let client = try await `IMAP.Client.holding Tests`.client()
            _ = try await client.examine(.inbox)

            #expect(try await client.search([.to("me"), .from("bank")]) == [5])
        }

        @Test(.timeLimit(.minutes(1)))
        func `larger and smaller leave out a message of exactly that size`() async throws {
            let client = try await `IMAP.Client.holding Tests`.client()
            _ = try await client.examine(.inbox)
            let size = UInt32(`IMAP.Client.holding Tests`.message(3, "16-Oct-2026 08:00:00 +0200", from: "Shop <orders@shop.example>", subject: "Order").raw.count)

            #expect(try await client.search([.uid(.init([3])), .larger(size)]).isEmpty)
            #expect(try await client.search([.uid(.init([3])), .smaller(size)]).isEmpty)
            #expect(try await client.search([.uid(.init([3])), .larger(size - 1)]) == [3])
            #expect(try await client.search([.uid(.init([3])), .smaller(size + 1)]) == [3])
        }

        @Test(.timeLimit(.minutes(1)))
        func `examining states what the mailbox holds`() async throws {
            let client = try await `IMAP.Client.holding Tests`.client()

            #expect(
                try await client.examine(.inbox).data == [
                    .flags(["\\Answered", "\\Flagged", "\\Deleted", "\\Seen", "\\Draft"]),
                    .exists(2),
                    .recent(0),
                    .condition(.init(status: .ok, code: .uidValidity(1), text: "UIDs valid")),
                ]
            )
        }

        @Test(.timeLimit(.minutes(1)))
        func `a fetch gives each attribute asked for, in order`() async throws {
            var account = `IMAP.Client.holding Tests`.account
            let raw = "Subject: Hi\r\n there\r\nnot a field\r\nTo: me\r\n\r\nBody\r\n\r\nmore"
            guard let time = IETF.RFC.`3501`.Date.Time(parsing: " 8-Oct-2026 23:30:00 -0100") else { preconditionFailure("invalid date-time") }
            account.mailboxes = [
                .init("inbox", messages: [.init(uid: 7, internalDate: time, flags: ["\\Seen"], raw: [Byte](utf8: raw))])
            ]
            let client = IMAP.Client.holding(account)
            try await client.login(user: "me@example.com", password: "secret")
            _ = try await client.examine(.inbox)

            let fetched = try await client.fetch(
                .all,
                [
                    .flags, .uid, .rfc822Size, .body(.whole, peek: true), .body(.header, peek: true), .body(.text, peek: true),
                    .body(.headerFields(["to", "subject"]), peek: true),
                ]
            )

            #expect(fetched.map(\.sequence) == [1])
            #expect(
                fetched.first?.items == [
                    .flags(["\\Seen"]),
                    .uid(7),
                    .rfc822Size(UInt32(raw.utf8.count)),
                    .body(.whole, origin: nil, data: [Byte](utf8: raw)),
                    .body(.header, origin: nil, data: [Byte](utf8: "Subject: Hi\r\n there\r\nnot a field\r\nTo: me\r\n\r\n")),
                    .body(.text, origin: nil, data: [Byte](utf8: "Body\r\n\r\nmore")),
                    .body(.headerFields(["to", "subject"]), origin: nil, data: [Byte](utf8: "Subject: Hi\r\n there\r\nTo: me\r\n\r\n")),
                ]
            )
        }

        @Test(.timeLimit(.minutes(1)))
        func `a greeting of PREAUTH needs no login`() async throws {
            var account = `IMAP.Client.holding Tests`.account
            account.greeting = .init(status: .preauth, code: nil, text: "welcome back")
            let client = IMAP.Client.holding(account)

            #expect(try await client.greeting() == account.greeting)
            #expect(try await client.list(reference: "", pattern: "INBOX").map(\.mailbox) == [.inbox])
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

        @Test(.timeLimit(.minutes(1)))
        func `a date at the edge of Int is compared, not a crash`() async throws {
            let client = try await `IMAP.Client.holding Tests`.client()
            _ = try await client.examine(.inbox)

            #expect(try await client.search([.before(.init(year: Int.max, month: .december, day: Int.max))]) == [3, 5])
            #expect(try await client.search([.since(.init(year: Int.min, month: .january, day: Int.min))]) == [3, 5])
        }

        @Test(.timeLimit(.minutes(1)), arguments: [("you@example.com", "secret"), ("me@example.com", "wrong")])
        func `a wrong user or a wrong password is refused`(user: String, password: String) async {
            await #expect(throws: IMAP.Error.failed(.init(status: .no, code: .other("AUTHENTICATIONFAILED"), text: "invalid credentials"))) {
                try await IMAP.Client.holding(`IMAP.Client.holding Tests`.account).login(user: user, password: password)
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `a second login is refused`() async throws {
            let client = try await `IMAP.Client.holding Tests`.client()

            await #expect(throws: IMAP.Error.failed(.init(status: .bad, code: nil, text: "already authenticated"))) {
                try await client.login(user: "me@example.com", password: "secret")
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `a login after a greeting of BYE finds the connection closed`() async {
            var account = `IMAP.Client.holding Tests`.account
            account.greeting = .init(status: .bye, code: nil, text: "go away")
            let client = IMAP.Client.holding(account)

            await #expect(throws: IMAP.Error.failed(account.greeting)) {
                _ = try await client.greeting()
            }
            await #expect(throws: IMAP.Error.closed) {
                try await client.login(user: "me@example.com", password: "secret")
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `every command refuses a value that cannot be quoted`() async throws {
            let client = try await `IMAP.Client.holding Tests`.client()

            await #expect(throws: IMAP.Error.unquotable("café")) {
                try await client.login(user: "café", password: "secret")
            }
            await #expect(throws: IMAP.Error.unquotable("café")) {
                _ = try await client.list(reference: "", pattern: "café")
            }
            await #expect(throws: IMAP.Error.unquotable("café")) {
                _ = try await client.examine(IETF.RFC.`3501`.Mailbox(rawValue: "café"))
            }
            _ = try await client.examine(.inbox)
            await #expect(throws: IMAP.Error.unquotable("invalid header field")) {
                _ = try await client.fetch(.all, [.body(.headerFields(["café"]), peek: true)])
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `an examine that fails leaves no mailbox examined`() async throws {
            let client = try await `IMAP.Client.holding Tests`.client()
            _ = try await client.examine(.inbox)

            await #expect(throws: IMAP.Error.failed(.init(status: .no, code: nil, text: "no such mailbox"))) {
                _ = try await client.examine(IETF.RFC.`3501`.Mailbox(rawValue: "Nowhere"))
            }
            await #expect(throws: IMAP.Error.failed(.init(status: .bad, code: nil, text: "no mailbox examined"))) {
                _ = try await client.search([.all])
            }
        }

        @Test(
            .timeLimit(.minutes(1)),
            arguments: [
                (.envelope, "ENVELOPE is not held in memory"),
                (.bodyStructure, "BODYSTRUCTURE is not held in memory"),
            ] as [(IETF.RFC.`3501`.Fetch.Attribute, String)]
        )
        func `an attribute that is not held is refused`(attribute: IETF.RFC.`3501`.Fetch.Attribute, text: String) async throws {
            let client = try await `IMAP.Client.holding Tests`.client()
            _ = try await client.examine(.inbox)

            await #expect(throws: IMAP.Error.failed(.init(status: .bad, code: nil, text: text))) {
                _ = try await client.fetch(.all, [attribute])
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `a mailbox without messages finds and fetches nothing`() async throws {
            let client = try await `IMAP.Client.holding Tests`.client()
            _ = try await client.examine(IETF.RFC.`3501`.Mailbox(rawValue: "Archive/2026"))

            #expect(try await client.search([.all]).isEmpty)
            #expect(try await client.fetch(.all, [.uid]).isEmpty)
        }

        @Test(.timeLimit(.minutes(1)))
        func `a message without an empty line is all header`() async throws {
            var account = `IMAP.Client.holding Tests`.account
            guard let time = IETF.RFC.`3501`.Date.Time(parsing: " 8-Oct-2026 23:30:00 -0100") else { preconditionFailure("invalid date-time") }
            account.mailboxes = [.init("INBOX", messages: [.init(uid: 1, internalDate: time, raw: [Byte](utf8: " folded\r\nSubject: Hi"))])]
            let client = IMAP.Client.holding(account)
            try await client.login(user: "me@example.com", password: "secret")
            _ = try await client.examine(.inbox)

            #expect(
                try await client.fetch(.all, [.uid, .body(.header, peek: true), .body(.text, peek: true)]).first?.items == [
                    .uid(1),
                    .body(.header, origin: nil, data: [Byte](utf8: " folded\r\nSubject: Hi")),
                    .body(.text, origin: nil, data: []),
                ]
            )
            #expect(try await client.search([.subject("hi")]) == [1])
        }

        @Test(
            .timeLimit(.minutes(1)),
            arguments: [
                ("", "", ""),
                ("\r\n\r\n", "\r\n\r\n", ""),
                ("\r\r\n\r\nBody", "\r\r\n\r\n", "Body"),
                ("A: b\r\n\r", "A: b\r\n\r", ""),
                ("A: b\r\n\r\n\r\n\r\n", "A: b\r\n\r\n", "\r\n\r\n"),
            ]
        )
        func `the first empty line ends the header`(raw: String, header: String, text: String) async throws {
            var account = `IMAP.Client.holding Tests`.account
            guard let time = IETF.RFC.`3501`.Date.Time(parsing: " 8-Oct-2026 23:30:00 -0100") else { preconditionFailure("invalid date-time") }
            account.mailboxes = [.init("INBOX", messages: [.init(uid: 1, internalDate: time, raw: [Byte](utf8: raw))])]
            let client = IMAP.Client.holding(account)
            try await client.login(user: "me@example.com", password: "secret")
            _ = try await client.examine(.inbox)

            #expect(
                try await client.fetch(.all, [.uid, .body(.header, peek: true), .body(.text, peek: true)]).first?.items == [
                    .uid(1),
                    .body(.header, origin: nil, data: [Byte](utf8: header)),
                    .body(.text, origin: nil, data: [Byte](utf8: text)),
                ]
            )
        }

        @Test(
            .timeLimit(.minutes(1)),
            arguments: [
                ("INBOX", ["INBOX"]),
                ("INBO", []),
                ("INBOXES", []),
                ("*2026", ["Archive/2026"]),
                ("%/%", ["Archive/2026"]),
                ("A*e/*", ["Archive/2026"]),
                ("", []),
            ]
        )
        func `a pattern matches a whole name`(pattern: String, names: [String]) async throws {
            let client = try await `IMAP.Client.holding Tests`.client()

            #expect(try await client.list(reference: "", pattern: pattern).map(\.mailbox.rawValue) == names)
        }
    }
}
