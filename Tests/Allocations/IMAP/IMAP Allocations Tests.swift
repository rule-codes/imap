#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Byte
    import IETF_RFC_3501
    import IMAP
    import Testing

    extension Allocations {
        struct Silent: IMAP.Transport {
            func send(_ bytes: [Byte]) async throws(IMAP.Error) {}

            func receive() async throws(IMAP.Error) -> [Byte] { [] }

            func close() async {}
        }

        @Test
        func `Client from a connection`() {
            let allowed = Set(IETF.RFC.`3501`.Command.Kind.allCases)
            Self.record("IMAP.Client.init(connection:allowed:readOnly:)", expected: 1) {
                Benchmark.consume(IMAP.Client(connection: Silent(), allowed: allowed, readOnly: true))
            }
        }

        @Test
        func `Reply from data and a completion`() {
            let data: [IETF.RFC.`3501`.Response.Data] = []
            let completion = IETF.RFC.`3501`.Response.Condition(status: .ok, code: nil, text: "done")
            Self.record("IMAP.Reply.init(data:completion:)", expected: 0) {
                Benchmark.consume(IMAP.Reply(data: data, completion: completion))
            }
        }
    }
#endif
