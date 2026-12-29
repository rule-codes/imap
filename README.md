# imap

Use this package when you want to read mail from an IMAP server: log in, list and examine mailboxes, search, and fetch messages.

Class: composition.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €2,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/imap", branch: "main")`
- `.product(name: "IMAP", package: "imap")`
- `.product(name: "IMAP Network Foundation Integration", package: "imap")`
- `.product(name: "IMAP Test Support", package: "imap")`

Module `Either` here has the same name as the one of pointfreeco/swift-prelude; to use both, write:

`.product(name: "Either", package: "swift-prelude", moduleAliases: ["Either": "PointFreeEither"])`

Module `Path` here has the same name as the one of mxcl/path.swift; to use both, write:

`.product(name: "Path", package: "path.swift", moduleAliases: ["Path": "MXPath"])`

Module `Path` here has the same name as the one of mxcl/swift-sh, and no alias is known to build both into one app.

Module `Tagged` here has the same name as the one of pointfreeco/swift-tagged; to use both, write:

`.product(name: "Tagged", package: "swift-tagged", moduleAliases: ["Tagged": "PointFreeTagged"])`

## Products

- `IMAP` (library)
- `IMAP Network Foundation Integration` (library)
- `IMAP Test Support` (library)

## Traits

- `Network`

## Platforms

- macOS 27
- iOS 27
- tvOS 27
- watchOS 27
- visionOS 27

## Interface

### IMAP

- `IMAP` (enum)
- `IMAP.Access` (enum)
- `IMAP.Client` (struct)
- `IMAP.Client.Interface` (protocol)
- `IMAP.Error` (enum)
- `IMAP.Reply` (struct)
- `IMAP.Transport` (protocol)

### IMAP_Test_Support

- `IMAP.Account` (struct)
- `IMAP.Account.Mailbox` (struct)
- `IMAP.Account.Message` (struct)

## Operations

### `IMAP.Client`

- `greeting()`
- `login(user:password:)`
- `list(reference:pattern:)`
- `examine(_:)`
- `search(_:)`
- `fetch(_:_:)`
- `logout()`
