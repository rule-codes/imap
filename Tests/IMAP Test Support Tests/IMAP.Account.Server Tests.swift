import IETF_RFC_9051
import IMAP
import Standard_Library_Extensions_Test_Support
import Testing

@testable import IMAP_Test_Support

@Suite
struct `IMAP.Account.Server Tests` {

    @Suite
    struct `Edge Case` {

        @Test(.hang)
        func `a count that IMAP cannot state in 32 bits is refused`() throws {
            #expect(try IMAP.Account.Server.number(0) == 0)
            #expect(try IMAP.Account.Server.number(4_294_967_295) == .max)
            #expect(throws: IMAP.Error.failed(.init(status: .no, code: nil, text: "4294967296 does not fit in 32 bits"))) {
                _ = try IMAP.Account.Server.number(4_294_967_296)
            }
        }
    }
}
