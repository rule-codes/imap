#if Network && canImport(Network)
    public import IMAP
    public import Network

    extension IMAP.Network {

        @frozen public struct Connection: Sendable {

            let connection: NWConnection
        }
    }
#endif
