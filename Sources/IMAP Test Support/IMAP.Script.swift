public import Byte_Test_Support
public import IMAP
import Synchronization

extension IMAP {
    public final class Script: IMAP.Transport {

        // SAFETY: a Mutex, not an actor: these fields change together in one step with no await inside; no atomic holds them.
        let state: Mutex<(replies: [[Byte]], sent: [String], closed: Bool)>

        public init(_ replies: [String]) {
            state = Mutex((replies: replies.map { [Byte](utf8: $0) }, sent: [], closed: false))
        }
    }
}

extension IMAP.Script {
    public var sent: [String] { state.withLock { $0.sent } }

    public var closed: Bool { state.withLock { $0.closed } }

    public func send(_ bytes: [Byte]) async throws(IMAP.Error) {
        state.withLock { $0.sent.append(String(decoding: bytes.map(\.bitPattern), as: UTF8.self)) }
    }

    public func receive() async throws(IMAP.Error) -> [Byte] {
        state.withLock { $0.replies.isEmpty ? [] : $0.replies.removeFirst() }
    }

    public func close() async {
        state.withLock { $0.closed = true }
    }
}
