#if Network && canImport(Network)
    import IMAP
    import IMAP_Network_Foundation_Integration
    import IETF_RFC_3986
    import Standard_Library_Extensions_Test_Support
    import Testing

    extension IMAP.Network.Connection {
        @Suite struct Test {
            @Suite struct `Edge Case` {}
        }
    }

    extension IMAP.Network.Connection.Test.`Edge Case` {

        @Test(.hang)
        func `a refused loopback connection is a transport error`() async throws {
            let host = try IETF.RFC.`3986`.URI.Host("127.0.0.1")
            await #expect(throws: IMAP.Error.self) {
                _ = try await IMAP.Network.Connection.connect(host: host, port: 1)
            }
        }
    }
#endif
