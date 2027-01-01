public import IETF_RFC_9051

extension IMAP {

    @frozen public enum Error: Swift.Error, Hashable {

        case refused(IETF.RFC.`9051`.Command.Kind)

        case unquotable(String)

        case unsupported(String)

        case transport(String)

        case busy

        case closed

        case malformed(String)

        case failed(IETF.RFC.`9051`.Response.Condition)
    }
}
