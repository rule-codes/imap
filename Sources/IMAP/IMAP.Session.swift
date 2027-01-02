import Byte
import IETF_RFC_3501
import IETF_RFC_9051

extension IMAP {

    actor Session<Connection: IMAP.Transport> {

        let connection: Connection

        let allowed: Set<IETF.RFC.`9051`.Command.Kind>

        var stream: IETF.RFC.`9051`.Response.Stream

        let readOnly: Bool

        var busy = false

        var revision = IMAP.Revision.rev1

        var counter: Int

        init(connection: Connection, allowed: Set<IETF.RFC.`9051`.Command.Kind>, readOnly: Bool) {
            self.connection = connection
            self.allowed = allowed
            self.readOnly = readOnly
            self.stream = IETF.RFC.`9051`.Response.Stream()
            self.counter = 0
        }
    }
}

extension IMAP.Session {

    static var largestSearch: Int { 1 << 24 }

    func login(user: String, password: String) async throws(IMAP.Error) {
        let command = IETF.RFC.`9051`.Command.login(user: user, password: password)
        try permit(command)
        try claim()
        defer { busy = false }
        try await negotiate(after: try await exchange(command))
    }

    func list(reference: String, pattern: String) async throws(IMAP.Error) -> [IETF.RFC.`9051`.Response.List] {
        try await send(.list(reference: reference, pattern: pattern)).data.compactMap { data -> IETF.RFC.`9051`.Response.List? in
            switch data {
            case .list(let list): list
            default: nil
            }
        }
    }

    func examine(_ mailbox: IETF.RFC.`9051`.Mailbox) async throws(IMAP.Error) -> IMAP.Reply {
        try await send(.examine(mailbox))
    }

    func search(_ keys: [IETF.RFC.`9051`.Search.Key]) async throws(IMAP.Error) -> [UInt32] {
        let returning: [IETF.RFC.`9051`.Search.Option] = revision == .rev2 ? [.all] : []
        var found: [UInt32] = []
        for case .esearch(let result) in try await send(.search(uid: true, returning: returning, keys)).data {
            guard let all = result.all else { continue }
            found += try [UInt32](expanding: all, atMost: Self.largestSearch - found.count)
        }
        return found
    }

    func fetch(
        _ uids: IETF.RFC.`9051`.SequenceSet,
        _ attributes: [IETF.RFC.`9051`.Fetch.Attribute]
    ) async throws(IMAP.Error) -> [(sequence: UInt32, items: [IETF.RFC.`9051`.Fetch.Item])] {
        try await send(.fetch(uid: true, uids, attributes)).data.compactMap { data -> (sequence: UInt32, items: [IETF.RFC.`9051`.Fetch.Item])? in
            switch data {
            case .fetch(let sequence, let items): (sequence: sequence, items: items)
            default: nil
            }
        }
    }

    func logout() async {
        do throws(IMAP.Error) {
            _ = try await send(.logout)
        } catch {
        }
        await connection.close()
    }
}

extension IMAP.Session {

    func greeting() async throws(IMAP.Error) -> IETF.RFC.`9051`.Response.Condition {
        try claim()
        defer { busy = false }
        switch try await response(as: revision) {
        case .untagged(.condition(let condition)) where condition.status == .preauth:
            try await negotiate(after: IMAP.Reply(data: [], completion: condition))
            return condition

        case .untagged(.condition(let condition)) where condition.status == .ok:
            return condition

        case .untagged(.condition(let condition)):
            throw .failed(condition)

        default:
            throw .malformed("expected a greeting")
        }
    }

    func negotiate(after reply: IMAP.Reply) async throws(IMAP.Error) {
        guard allowed.contains(.enable) else { return }
        var advertised = Self.capabilities(in: reply)
        if advertised == nil, allowed.contains(.capability) {
            do throws(IMAP.Error) {
                advertised = Self.capabilities(in: try await exchange(.capability))
            } catch {
                guard case .failed(let condition) = error, condition.status != .bye else { throw error }
            }
        }
        guard let advertised, advertised.contains("IMAP4REV2") else { return }
        var enabled = false
        do throws(IMAP.Error) {
            for case .enabled(let names) in try await exchange(.enable(["IMAP4rev2"]), as: .rev2).data {
                enabled = enabled || names.contains { $0.uppercased() == "IMAP4REV2" }
            }
        } catch {
            guard case .failed(let condition) = error, condition.status != .bye else { throw error }
        }
        if enabled || !advertised.contains("IMAP4REV1") {
            revision = .rev2
        }
    }

    static func capabilities(in reply: IMAP.Reply) -> Set<String>? {
        if case .capability(let names) = reply.completion.code {
            return Set(names.map { $0.uppercased() })
        }
        for case .capability(let names) in reply.data {
            return Set(names.map { $0.uppercased() })
        }
        return nil
    }

    func claim() throws(IMAP.Error) {
        guard !busy else { throw .busy }
        busy = true
    }

    func send(_ command: IETF.RFC.`9051`.Command) async throws(IMAP.Error) -> IMAP.Reply {
        try permit(command)
        try claim()
        defer { busy = false }
        return try await exchange(command)
    }

    func permit(_ command: IETF.RFC.`9051`.Command) throws(IMAP.Error) {
        guard allowed.contains(command.kind) else { throw .refused(command.kind) }
        if readOnly, case .fetch(_, _, let attributes) = command,
            attributes.contains(where: {
                switch $0 {
                case .body(_, peek: false), .binary(_, peek: false): true
                default: false
                }
            })
        {
            throw .refused(.fetch)
        }
    }

    func exchange(_ command: IETF.RFC.`9051`.Command, as requested: IMAP.Revision? = nil) async throws(IMAP.Error) -> IMAP.Reply {
        let spoken = requested ?? revision
        counter += 1
        let name = "A\(counter)"
        try await connection.send(try Self.line(command, tag: name, as: spoken))
        var data: [IETF.RFC.`9051`.Response.Data] = []
        while true {
            switch try await response(as: spoken) {
            case .untagged(.condition(let condition)) where condition.status == .bye && command.kind != .logout:
                await connection.close()
                throw .failed(condition)

            case .untagged(let item):
                data.append(item)

            case .tagged(let received, let condition) where received == IETF.RFC.`9051`.Tag(rawValue: name):
                guard condition.status == .ok else { throw .failed(condition) }
                return IMAP.Reply(data: data, completion: condition)

            case .tagged, .continuation:
                throw .malformed("unexpected response while waiting for \(name)")
            }
        }
    }

    static func line(_ command: IETF.RFC.`9051`.Command, tag: String, as revision: IMAP.Revision) throws(IMAP.Error) -> [Byte] {
        switch revision {
        case .rev1:
            let translated = try IETF.RFC.`3501`.Command(command)
            do throws(IETF.RFC.`3501`.Command.Error) {
                return try [Byte](translated, tag: IETF.RFC.`3501`.Tag(rawValue: tag))
            } catch {
                switch error {
                case .unquotable(let value): throw .unquotable(value)
                }
            }

        case .rev2:
            do throws(IETF.RFC.`9051`.Command.Error) {
                return try [Byte](command, tag: IETF.RFC.`9051`.Tag(rawValue: tag))
            } catch {
                switch error {
                case .unquotable(let value): throw .unquotable(value)
                }
            }
        }
    }

    func response(as spoken: IMAP.Revision) async throws(IMAP.Error) -> IETF.RFC.`9051`.Response {
        while true {
            if let bytes = stream.next() {
                return try Self.parse(bytes, as: spoken)
            }
            let chunk = try await connection.receive()
            guard !chunk.isEmpty else { throw .closed }
            stream.append(chunk)
        }
    }

    static func parse(_ bytes: [Byte], as revision: IMAP.Revision) throws(IMAP.Error) -> IETF.RFC.`9051`.Response {
        if revision == .rev1 {
            do throws(IETF.RFC.`3501`.Response.Error) {
                switch try IETF.RFC.`3501`.Response(binary: bytes) {
                case .untagged(let data): if let data = IETF.RFC.`9051`.Response.Data(data) { return .untagged(data) }
                case .tagged, .continuation: break
                }
            } catch {
                switch error {
                case .malformed(let reason): throw .malformed(reason)
                case .expected(let byte, let position): throw .malformed("expected \(Character(Unicode.Scalar(byte))) at \(position)")
                case .expectedNumber(let position): throw .malformed("expected a number at \(position)")
                case .expectedString(let position): throw .malformed("expected a string at \(position)")
                }
            }
        }
        do throws(IETF.RFC.`9051`.Response.Error) {
            return try IETF.RFC.`9051`.Response(binary: bytes)
        } catch {
            switch error {
            case .malformed(let reason): throw .malformed(reason)
            case .expected(let byte, let position): throw .malformed("expected \(Character(Unicode.Scalar(byte))) at \(position)")
            case .expectedNumber(let position): throw .malformed("expected a number at \(position)")
            case .expectedString(let position): throw .malformed("expected a string at \(position)")
            }
        }
    }
}
