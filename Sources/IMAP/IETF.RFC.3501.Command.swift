package import IETF_RFC_3501
package import IETF_RFC_9051

extension IETF.RFC.`3501`.Command {

    package init(_ command: IETF.RFC.`9051`.Command) throws(IMAP.Error) {
        switch command {
        case .capability: self = .capability
        case .noop: self = .noop
        case .logout: self = .logout
        case .login(let user, let password): self = .login(user: user, password: password)

        case .list(let reference, let pattern, let selecting, let returning) where selecting.isEmpty && returning.isEmpty:
            self = .list(reference: reference, pattern: pattern)

        case .examine(let mailbox): self = .examine(.init(rawValue: mailbox.rawValue))

        case .search(let uid, let returning, let keys) where returning.isEmpty:
            self = .search(uid: uid, try keys.map { (key: IETF.RFC.`9051`.Search.Key) throws(IMAP.Error) in try .init(key) })

        case .fetch(let uid, let set, let attributes):
            self = .fetch(uid: uid, .init(set), try attributes.map { (attribute: IETF.RFC.`9051`.Fetch.Attribute) throws(IMAP.Error) in try .init(attribute) })

        case .enable: throw .unsupported("ENABLE")
        case .list: throw .unsupported("LIST options")
        case .search: throw .unsupported("SEARCH RETURN")
        }
    }
}
