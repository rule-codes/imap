import Byte
import IETF_RFC_3501
import IMAP
import Synchronization

extension IMAP.Account {
    final class Server: Sendable {
        let account: IMAP.Account

        // swift-linter:disable:next lock without reason
        // REASON: the scripted transport answers each command in a synchronous call that records and replays bytes; no await inside.
        let state: Mutex<State>

        init(_ account: IMAP.Account) {
            self.account = account
            self.state = Mutex(State())
        }
    }
}

extension IMAP.Account.Server {
    func greeting() throws(IMAP.Error) -> IETF.RFC.`3501`.Response.Condition {
        let greeting = account.greeting
        switch greeting.status {
        case .ok:
            return greeting

        case .preauth:
            state.withLock { $0.authenticated = true }
            return greeting

        case .bye, .no, .bad:
            state.withLock { $0.out = true }
            throw .failed(greeting)
        }
    }

    func login(user: String, password: String) throws(IMAP.Error) {
        try Self.quotable(.login(user: user, password: password))
        let current = state.withLock { $0 }
        guard !current.out else { throw .closed }
        guard !current.authenticated else { throw Self.refusal(.bad, "already authenticated") }
        guard user == account.user, password == account.password else {
            throw .failed(.init(status: .no, code: .other("AUTHENTICATIONFAILED"), text: "invalid credentials"))
        }
        state.withLock { $0.authenticated = true }
    }

    func list(reference: String, pattern: String) throws(IMAP.Error) -> [IETF.RFC.`3501`.Response.List] {
        try Self.quotable(.list(reference: reference, pattern: pattern))
        try authenticated()
        let wanted = Array(reference + pattern)
        return account.mailboxes
            .filter { Self.matches(Array($0.name), wanted) }
            .map { IETF.RFC.`3501`.Response.List(attributes: $0.attributes, delimiter: "/", mailbox: IETF.RFC.`3501`.Mailbox(rawValue: $0.name)) }
    }

    func examine(_ mailbox: IETF.RFC.`3501`.Mailbox) throws(IMAP.Error) -> IMAP.Reply {
        try Self.quotable(.examine(mailbox))
        try authenticated()
        guard
            let index = account.mailboxes.firstIndex(where: {
                IETF.RFC.`3501`.Mailbox(rawValue: $0.name) == mailbox || (mailbox == .inbox && $0.name.uppercased() == "INBOX")
            }),
            !account.mailboxes[index].attributes.contains(where: { $0.lowercased() == "\\noselect" })
        else {
            state.withLock { $0.examined = nil }
            throw Self.refusal(.no, "no such mailbox")
        }
        state.withLock { $0.examined = index }
        let held = account.mailboxes[index]
        return IMAP.Reply(
            data: [
                .flags(["\\Answered", "\\Flagged", "\\Deleted", "\\Seen", "\\Draft"]),
                .exists(UInt32(held.messages.count)),
                .recent(0),
                .condition(.init(status: .ok, code: .uidValidity(1), text: "UIDs valid")),
            ],
            completion: .init(status: .ok, code: .readOnly, text: "EXAMINE completed")
        )
    }

    func search(_ keys: [IETF.RFC.`3501`.Search.Key]) throws(IMAP.Error) -> [UInt32] {
        try Self.quotable(.search(uid: true, keys))
        let messages = try examined()
        let largest = messages.map(\.uid).max() ?? 0
        return messages.filter { message in keys.allSatisfy { Self.matches($0, message, largest: largest) } }.map(\.uid)
    }

    func fetch(
        _ uids: IETF.RFC.`3501`.SequenceSet,
        _ attributes: [IETF.RFC.`3501`.Fetch.Attribute]
    ) throws(IMAP.Error) -> [(sequence: UInt32, items: [IETF.RFC.`3501`.Fetch.Item])] {
        try Self.quotable(.fetch(uid: true, uids, attributes))
        let messages = try examined()
        let largest = messages.map(\.uid).max() ?? 0
        var fetched: [(sequence: UInt32, items: [IETF.RFC.`3501`.Fetch.Item])] = []
        for (index, message) in messages.enumerated() where Self.contains(uids, message.uid, largest: largest) {
            var items: [IETF.RFC.`3501`.Fetch.Item] = attributes.contains(.uid) ? [] : [.uid(message.uid)]
            for attribute in attributes {
                switch attribute {
                case .uid: items.append(.uid(message.uid))
                case .flags: items.append(.flags(message.flags))
                case .internalDate: items.append(.internalDate(message.internalDate))
                case .rfc822Size: items.append(.rfc822Size(UInt32(message.raw.count)))
                case .body(let section, _): items.append(.body(section, origin: nil, data: Self.section(section, of: message.raw)))
                case .envelope: throw Self.refusal(.bad, "ENVELOPE is not held in memory")
                case .bodyStructure: throw Self.refusal(.bad, "BODYSTRUCTURE is not held in memory")
                }
            }
            fetched.append((sequence: UInt32(index + 1), items: items))
        }
        return fetched
    }

    func logout() {
        state.withLock { $0 = State(authenticated: false, examined: nil, out: true) }
    }
}

extension IMAP.Account.Server {
    static func refusal(_ status: IETF.RFC.`3501`.Response.Status, _ text: String) -> IMAP.Error {
        .failed(.init(status: status, code: nil, text: text))
    }

    static func quotable(_ command: IETF.RFC.`3501`.Command) throws(IMAP.Error) {
        do throws(IETF.RFC.`3501`.Command.Error) {
            _ = try [Byte](command, tag: IETF.RFC.`3501`.Tag(rawValue: "A0"))
        } catch {
            switch error {
            case .unquotable(let value): throw .unquotable(value)
            }
        }
    }

    func authenticated() throws(IMAP.Error) {
        let current = state.withLock { $0 }
        guard !current.out else { throw .closed }
        guard current.authenticated else { throw Self.refusal(.bad, "not authenticated") }
    }

    func examined() throws(IMAP.Error) -> [IMAP.Account.Message] {
        try authenticated()
        guard let index = state.withLock({ $0.examined }) else { throw Self.refusal(.bad, "no mailbox examined") }
        return account.mailboxes[index].messages
    }

    static func matches(_ name: ArraySlice<Character>, _ pattern: ArraySlice<Character>) -> Bool {
        guard let first = pattern.first else { return name.isEmpty }
        switch first {
        case "*", "%":
            var rest = name
            while true {
                if matches(rest, pattern.dropFirst()) { return true }
                guard let next = rest.first, first == "*" || next != "/" else { return false }
                rest = rest.dropFirst()
            }

        default:
            guard let next = name.first, next == first else { return false }
            return matches(name.dropFirst(), pattern.dropFirst())
        }
    }

    static func matches(_ name: [Character], _ pattern: [Character]) -> Bool {
        matches(name[...], pattern[...])
    }

    static func contains(_ set: IETF.RFC.`3501`.SequenceSet, _ uid: UInt32, largest: UInt32) -> Bool {
        set.ranges.contains { range in
            let upper = range.upper ?? largest
            return min(range.lower, upper) <= uid && uid <= max(range.lower, upper)
        }
    }
}

extension IMAP.Account.Server {
    static func matches(_ key: IETF.RFC.`3501`.Search.Key, _ message: IMAP.Account.Message, largest: UInt32) -> Bool {
        switch key {
        case .all: true
        case .from(let value): field("From", of: message.raw, contains: value)
        case .to(let value): field("To", of: message.raw, contains: value)
        case .subject(let value): field("Subject", of: message.raw, contains: value)
        case .header(let name, let value): field(name, of: message.raw, contains: value)
        case .body(let value): text(section(.text, of: message.raw), contains: value)
        case .text(let value): text(message.raw, contains: value)
        case .since(let date): day(message.internalDate).map { $0 >= day(date) } ?? false
        case .before(let date): day(message.internalDate).map { $0 < day(date) } ?? false
        case .on(let date): day(message.internalDate).map { $0 == day(date) } ?? false
        case .uid(let set): contains(set, message.uid, largest: largest)
        case .larger(let size): message.raw.count > Int(size)
        case .smaller(let size): message.raw.count < Int(size)
        case .not(let inner): !matches(inner, message, largest: largest)
        case .or(let left, let right): matches(left, message, largest: largest) || matches(right, message, largest: largest)
        case .and(let keys): keys.allSatisfy { matches($0, message, largest: largest) }
        }
    }

    static func field(_ name: String, of raw: [Byte], contains value: String) -> Bool {
        fields(of: raw).contains { field in
            field.name.lowercased() == name.lowercased() && (value.isEmpty || field.value.lowercased().contains(value.lowercased()))
        }
    }

    static func text(_ bytes: [Byte], contains value: String) -> Bool {
        String(decoding: bytes.map(\.bitPattern), as: UTF8.self).lowercased().contains(value.lowercased())
    }

    static func fields(of raw: [Byte]) -> [(name: String, value: String, lines: String)] {
        let header = String(decoding: section(.header, of: raw).map(\.bitPattern), as: UTF8.self)
        var fields: [(name: String, value: String, lines: String)] = []
        for line in header.split(separator: "\r\n", omittingEmptySubsequences: true) {
            if let first = line.first, first == " " || first == "\t", let last = fields.indices.last {
                fields[last].value += String(line)
                fields[last].lines += String(line) + "\r\n"
            } else if let colon = line.firstIndex(of: ":") {
                fields.append((name: String(line[..<colon]), value: String(line[line.index(after: colon)...]), lines: String(line) + "\r\n"))
            }
        }
        return fields
    }

    static func section(_ section: IETF.RFC.`3501`.Fetch.Section, of raw: [Byte]) -> [Byte] {
        let end = [Byte](utf8: "\r\n\r\n")
        let split = raw.indices.first { raw[$0...].starts(with: end) }.map { $0 + end.count } ?? raw.count
        switch section {
        case .whole:
            return raw

        case .header:
            return Array(raw[..<split])

        case .text:
            return Array(raw[split...])

        case .headerFields(let names):
            let wanted = Set(names.map { $0.lowercased() })
            let lines = fields(of: raw).filter { wanted.contains($0.name.lowercased()) }.map(\.lines).joined()
            return [Byte](utf8: lines + "\r\n")
        }
    }

    static func day(_ internalDate: String) -> Int? {
        let date = internalDate.drop { $0 == " " }.prefix { $0 != " " }
        let parts = date.split(separator: "-")
        guard parts.count == 3, let day = Int(parts[0]), let year = Int(parts[2]),
            let month = IETF.RFC.`3501`.Date.Month.allCases.first(where: { $0.abbreviation.lowercased() == parts[1].lowercased() })
        else { return nil }
        return year * 10_000 + number(month) * 100 + day
    }

    static func day(_ date: IETF.RFC.`3501`.Date) -> Int {
        date.year * 10_000 + number(date.month) * 100 + date.day
    }

    static func number(_ month: IETF.RFC.`3501`.Date.Month) -> Int {
        (IETF.RFC.`3501`.Date.Month.allCases.firstIndex(of: month) ?? 0) + 1
    }
}
