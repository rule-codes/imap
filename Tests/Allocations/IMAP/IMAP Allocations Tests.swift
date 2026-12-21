#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Byte
    import IETF_RFC_3501
    import IMAP
    import Synchronization
    import Testing

    extension Allocations {
        struct Silent: IMAP.Transport {
            func send(_ bytes: [Byte]) async throws(IMAP.Error) {}

            func receive() async throws(IMAP.Error) -> [Byte] { [] }

            func close() async {}
        }

        final class Answer: IMAP.Transport {
            // SAFETY: a Mutex, not an actor: it guards only short appends and reads of this record, none across an await; no atomic holds a collection.
            let pending = Mutex<[Byte]?>(nil)

            func send(_ bytes: [Byte]) async throws(IMAP.Error) {
                let tag = bytes.prefix { $0.bitPattern != 0x20 }
                pending.withLock { $0 = [Byte](tag) }
            }

            func receive() async throws(IMAP.Error) -> [Byte] {
                guard let tag = pending.withLock({ $0.take() }) else { return [Byte](utf8: "* OK ready\r\n") }
                return tag + [Byte](utf8: " OK done\r\n")
            }

            func close() async {}
        }

        @Test(.timeLimit(.minutes(1)))
        func `Client from a connection`() {
            let allowed = Set(IETF.RFC.`3501`.Command.Kind.allCases)
            Self.record("IMAP.Client.init(over:allowed:access:)", expected: 1) {
                Benchmark.consume(IMAP.Client(over: Silent(), allowed: allowed, access: .readOnly))
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `Reply from data and a completion`() {
            let data: [IETF.RFC.`3501`.Response.Data] = []
            let completion = IETF.RFC.`3501`.Response.Condition(status: .ok, code: nil, text: "done")
            Self.record("IMAP.Reply.init(data:completion:)", expected: 0) {
                Benchmark.consume(IMAP.Reply(data: data, completion: completion))
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `Client greeting`() {
            let client = IMAP.Client(over: Answer())
            Self.record("IMAP.Client.greeting()", expected: 32) {
                do throws(IMAP.Error) {
                    Benchmark.consume(try await client.greeting())
                } catch {}
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `Client login`() {
            let client = IMAP.Client(over: Answer())
            Self.record("IMAP.Client.login(user:password:)", expected: 40) {
                do throws(IMAP.Error) {
                    Benchmark.consume(try await client.login(user: "me", password: "secret"))
                } catch {}
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `Client list`() {
            let client = IMAP.Client(over: Answer())
            Self.record("IMAP.Client.list(reference:pattern:)", expected: 38) {
                do throws(IMAP.Error) {
                    Benchmark.consume(try await client.list(reference: "", pattern: "*"))
                } catch {}
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `Client examine`() {
            let client = IMAP.Client(over: Answer())
            Self.record("IMAP.Client.examine(_:)", expected: 40) {
                do throws(IMAP.Error) {
                    Benchmark.consume(try await client.examine(.inbox))
                } catch {}
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `Client search`() {
            let client = IMAP.Client(over: Answer())
            let keys: [IETF.RFC.`3501`.Search.Key] = [.all]
            Self.record("IMAP.Client.search(_:)", expected: 41) {
                do throws(IMAP.Error) {
                    Benchmark.consume(try await client.search(keys))
                } catch {}
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `Client fetch`() {
            let client = IMAP.Client(over: Answer())
            let uids = IETF.RFC.`3501`.SequenceSet([4])
            let attributes: [IETF.RFC.`3501`.Fetch.Attribute] = [.uid]
            Self.record("IMAP.Client.fetch(_:_:)", expected: 42) {
                do throws(IMAP.Error) {
                    Benchmark.consume(try await client.fetch(uids, attributes))
                } catch {}
            }
        }

        @Test(.timeLimit(.minutes(1)))
        func `Client logout`() {
            let client = IMAP.Client(over: Answer())
            Self.record("IMAP.Client.logout()", expected: 38) {
                await client.logout()
            }
        }
    }
#endif
