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

        @Test
        func `Client greeting`() {
            let client = IMAP.Client(connection: Answer())
            Self.record("IMAP.Client.greeting()", expected: 32) {
                do throws(IMAP.Error) {
                    Benchmark.consume(try await client.greeting())
                } catch {}
            }
        }

        @Test
        func `Client login`() {
            let client = IMAP.Client(connection: Answer())
            Self.record("IMAP.Client.login(user:password:)", expected: 40) {
                do throws(IMAP.Error) {
                    Benchmark.consume(try await client.login(user: "me", password: "secret"))
                } catch {}
            }
        }

        @Test
        func `Client list`() {
            let client = IMAP.Client(connection: Answer())
            Self.record("IMAP.Client.list(reference:pattern:)", expected: 38) {
                do throws(IMAP.Error) {
                    Benchmark.consume(try await client.list(reference: "", pattern: "*"))
                } catch {}
            }
        }

        @Test
        func `Client examine`() {
            let client = IMAP.Client(connection: Answer())
            Self.record("IMAP.Client.examine(_:)", expected: 40) {
                do throws(IMAP.Error) {
                    Benchmark.consume(try await client.examine(.inbox))
                } catch {}
            }
        }

        @Test
        func `Client search`() {
            let client = IMAP.Client(connection: Answer())
            let keys: [IETF.RFC.`3501`.Search.Key] = [.all]
            Self.record("IMAP.Client.search(_:)", expected: 41) {
                do throws(IMAP.Error) {
                    Benchmark.consume(try await client.search(keys))
                } catch {}
            }
        }

        @Test
        func `Client fetch`() {
            let client = IMAP.Client(connection: Answer())
            let uids = IETF.RFC.`3501`.SequenceSet([4])
            let attributes: [IETF.RFC.`3501`.Fetch.Attribute] = [.uid]
            Self.record("IMAP.Client.fetch(_:_:)", expected: 42) {
                do throws(IMAP.Error) {
                    Benchmark.consume(try await client.fetch(uids, attributes))
                } catch {}
            }
        }

        @Test
        func `Client send`() {
            let client = IMAP.Client(connection: Answer())
            Self.record("IMAP.Client.send(_:)", expected: 38) {
                do throws(IMAP.Error) {
                    Benchmark.consume(try await client.send(.noop))
                } catch {}
            }
        }

        @Test
        func `Client close`() {
            let client = IMAP.Client(connection: Answer())
            Self.record("IMAP.Client.close()", expected: 2) {
                await client.close()
            }
        }

        @Test
        func `Client logout`() {
            let client = IMAP.Client(connection: Answer())
            Self.record("IMAP.Client.logout()", expected: 38) {
                await client.logout()
            }
        }
    }
#endif
