import IETF_RFC_9051
public import IMAP

extension IMAP {
    public enum Laws {}
}

extension IMAP.Laws {
    public static func logout(_ client: IMAP.Client) async -> Bool {
        await client.logout()
        do throws(IMAP.Error) {
            _ = try await client.examine(.inbox)
            return false
        } catch {
            return true
        }
    }

    public static func close(_ transport: some IMAP.Transport) async -> Bool {
        await transport.close()
        do throws(IMAP.Error) { return try await transport.receive().isEmpty } catch { return true }
    }
}
