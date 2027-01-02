import IMAP
import IMAP_Test_Support
import Standard_Library_Extensions_Test_Support
import Testing

@Suite
struct `IMAP.Laws Tests` {

    @Test(.hang)
    func `a client in memory refuses a command after logout`() async {
        let account = IMAP.Account(user: "me@example.com", password: "secret", mailboxes: [IMAP.Account.Mailbox("INBOX")])

        #expect(await IMAP.Laws.logout(IMAP.Client.holding(account)))
    }

    @Test(.hang)
    func `a scripted transport receives nothing after close`() async {
        #expect(await IMAP.Laws.close(IMAP.Script(["* OK ready\r\n"])))
    }
}
