import Byte
import IETF_RFC_3501

extension IMAP {

    actor Session<Connection: IMAP.Transport> {

        let connection: Connection

        let allowed: Set<IETF.RFC.`3501`.Command.Kind>

        var stream: IETF.RFC.`3501`.Response.Stream

        let readOnly: Bool

        var busy = false

        var counter: Int

        init(connection: Connection, allowed: Set<IETF.RFC.`3501`.Command.Kind>, readOnly: Bool) {
            self.connection = connection
            self.allowed = allowed
            self.readOnly = readOnly
            self.stream = IETF.RFC.`3501`.Response.Stream()
            self.counter = 0
        }
    }
}

extension IMAP.Session {

    func login(user: String, password: String) async throws(IMAP.Error) {
        _ = try await send(.login(user: user, password: password))
    }

    func list(reference: String, pattern: String) async throws(IMAP.Error) -> [IETF.RFC.`3501`.Response.List] {
        try await send(.list(reference: reference, pattern: pattern)).data.compactMap { data -> IETF.RFC.`3501`.Response.List? in
            switch data {
            case .list(let list): list
            default: nil
            }
        }
    }

    func examine(_ mailbox: IETF.RFC.`3501`.Mailbox) async throws(IMAP.Error) -> IMAP.Reply {
        try await send(.examine(mailbox))
    }

    func search(_ keys: [IETF.RFC.`3501`.Search.Key]) async throws(IMAP.Error) -> [UInt32] {
        try await send(.search(uid: true, keys)).data.flatMap { data -> [UInt32] in
            switch data {
            case .search(let numbers): numbers
            default: []
            }
        }
    }

    func fetch(
        _ uids: IETF.RFC.`3501`.SequenceSet,
        _ attributes: [IETF.RFC.`3501`.Fetch.Attribute]
    ) async throws(IMAP.Error) -> [(sequence: UInt32, items: [IETF.RFC.`3501`.Fetch.Item])] {
        try await send(.fetch(uid: true, uids, attributes)).data.compactMap { data -> (sequence: UInt32, items: [IETF.RFC.`3501`.Fetch.Item])? in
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

    func greeting() async throws(IMAP.Error) -> IETF.RFC.`3501`.Response.Condition {
        guard !busy else { throw .busy }
        busy = true
        defer { busy = false }
        switch try await response() {
        case .untagged(.condition(let condition)) where condition.status == .ok || condition.status == .preauth:
            return condition

        case .untagged(.condition(let condition)):
            throw .failed(condition)

        default:
            throw .malformed("expected a greeting")
        }
    }

    func send(_ command: IETF.RFC.`3501`.Command) async throws(IMAP.Error) -> IMAP.Reply {
        guard allowed.contains(command.kind) else { throw .refused(command.kind) }
        if readOnly, case .fetch(_, _, let attributes) = command,
            attributes.contains(where: { if case .body(_, peek: false) = $0 { true } else { false } })
        {
            throw .refused(.fetch)
        }
        guard !busy else { throw .busy }
        busy = true
        defer { busy = false }
        counter += 1
        let name = "A\(counter)"
        let tag = IETF.RFC.`3501`.Tag(rawValue: name)
        let line: [Byte]
        do throws(IETF.RFC.`3501`.Command.Error) {
            line = try [Byte](command, tag: tag)
        } catch {
            switch error {
            case .unquotable(let value): throw .unquotable(value)
            }
        }
        try await connection.send(line)
        var data: [IETF.RFC.`3501`.Response.Data] = []
        while true {
            switch try await response() {
            case .untagged(.condition(let condition)) where condition.status == .bye && command.kind != .logout:
                await connection.close()
                throw .failed(condition)

            case .untagged(let item):
                data.append(item)

            case .tagged(let received, let condition) where received == tag:
                guard condition.status == .ok else { throw .failed(condition) }
                return IMAP.Reply(data: data, completion: condition)

            case .tagged, .continuation:
                throw .malformed("unexpected response while waiting for \(name)")
            }
        }
    }

    func response() async throws(IMAP.Error) -> IETF.RFC.`3501`.Response {
        while true {
            if let bytes = stream.next() {
                do throws(IETF.RFC.`3501`.Response.Error) {
                    return try IETF.RFC.`3501`.Response(binary: bytes)
                } catch {
                    switch error {
                    case .malformed(let reason): throw .malformed(reason)
                    case .expected(let byte, let position): throw .malformed("expected \(Character(Unicode.Scalar(byte))) at \(position)")
                    case .expectedNumber(let position): throw .malformed("expected a number at \(position)")
                    case .expectedString(let position): throw .malformed("expected a string at \(position)")
                    }
                }
            }
            let chunk = try await connection.receive()
            guard !chunk.isEmpty else { throw .closed }
            stream.append(chunk)
        }
    }
}
