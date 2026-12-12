// The parser's configurable limits (the ROADMAP's "Fixed choices": input
// size, tree depth, node count, and attribute count, each with an error
// rather than a crash or a hang past it). The limits are checked as the
// tree is built; exceeding one stops the parse and records an error.

import Foundation

/// The parser's configurable limits. A limit of nil means "no limit".
/// Exceeding any limit stops the parse (the tree built so far is returned)
/// and records the corresponding error, so a hostile input fails fast rather
/// than crashing or hanging.
public struct ParserLimits: Sendable {
    /// The maximum number of input characters (bytes for the byte path).
    /// nil means no limit.
    public var maxInputSize: Int?
    /// The maximum depth of the tree (the stack of open elements). nil means
    /// no limit. The spec's own nesting does not cap it; this is the
    /// library's own guard.
    public var maxTreeDepth: Int?
    /// The maximum number of nodes in the tree. nil means no limit.
    public var maxNodeCount: Int?
    /// The maximum number of attributes on a single element. nil means no
    /// limit.
    public var maxAttributeCount: Int?

    public init(maxInputSize: Int? = nil,
                maxTreeDepth: Int? = nil,
                maxNodeCount: Int? = nil,
                maxAttributeCount: Int? = nil) {
        self.maxInputSize = maxInputSize
        self.maxTreeDepth = maxTreeDepth
        self.maxNodeCount = maxNodeCount
        self.maxAttributeCount = maxAttributeCount
    }

    /// The default limits: generous guards that stop a hostile input without
    /// affecting ordinary documents.
    public static let `default` = ParserLimits(
        maxInputSize: 64 * 1024 * 1024,   // 64 MiB
        maxTreeDepth: 1024,
        maxNodeCount: 4 * 1024 * 1024,    // 4 Mi nodes
        maxAttributeCount: 4096
    )
}