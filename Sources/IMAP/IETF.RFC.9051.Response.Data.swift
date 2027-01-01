import IETF_RFC_3501
import IETF_RFC_9051

extension IETF.RFC.`9051`.Response.Data {

    init(_ data: IETF.RFC.`3501`.Response.Data) {
        switch data {
        case .condition(let condition): self = .condition(.init(status: .init(condition.status), code: nil, text: condition.text))
        case .capability(let names): self = .capability(names)
        case .list(let list): self = .list(.init(attributes: list.attributes, delimiter: list.delimiter, mailbox: .init(rawValue: list.mailbox.rawValue)))
        case .flags(let flags): self = .flags(flags)
        case .exists(let count): self = .exists(count)
        case .recent(let count): self = .other("\(count) RECENT")
        case .expunge(let sequence): self = .expunge(sequence)
        case .search(let numbers): self = .esearch(.init(uid: true, all: .init(numbers)))
        case .fetch(let sequence, let items): self = .fetch(sequence, items.map { .init($0) })
        case .other(let line): self = .other(line)
        }
    }
}
