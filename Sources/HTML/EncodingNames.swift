// The encoding label table (§1.4 of the Encoding Standard's "get an
// encoding" and the HTML parser's `encoding` parameter). The parser's
// public API takes a String.Encoding; this maps those to the Encoding
// Standard's names and the sniffing result back.

import Foundation

extension String.Encoding {
    /// The Encoding Standard's name for this String.Encoding, or nil when
    /// the standard has no equivalent (the parser then treats the encoding
    /// as unknown and sniffs).
    public var encodingStandardName: String? {
        switch self {
        case .utf8: return "UTF-8"
        case .utf16: return "UTF-16LE"
        case .utf16BigEndian: return "UTF-16BE"
        case .utf16LittleEndian: return "UTF-16LE"
        case .isoLatin1: return "windows-1252"
        case .isoLatin2: return "ISO-8859-2"
        case .shiftJIS: return "Shift_JIS"
        case .windowsCP1250: return "windows-1250"
        case .windowsCP1251: return "windows-1251"
        case .windowsCP1252: return "windows-1252"
        case .windowsCP1253: return "windows-1253"
        case .windowsCP1254: return "windows-1254"
        case .nonLossyASCII: return "UTF-8"
        case .unicode: return "UTF-16LE"
        case .symbol: return nil
        case .nextstep: return nil
        case .utf32: return nil
        case .utf32LittleEndian: return nil
        case .utf32BigEndian: return nil
        default: return nil
        }
    }
}