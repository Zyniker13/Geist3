// The quirks-mode determination (§13.2.6.4.3.2's "set the Document to quirks
// mode" list): a DOCTYPE token puts the Document in quirks mode when it matches
// one of the conditions below. The tree builder sets `quirksMode` from the
// doctype token in the initial insertion mode.

import Foundation

extension TreeBuilder {
    /// Whether the Document is in quirks mode (§13.2.6.4.3.2). Set from the
    /// doctype token; false until a doctype is seen or the doctype matches a
    /// quirks condition.
    ///
    /// The quirks-mode DOCTYPE conditions (the "set the Document to quirks
    /// mode" list): each is a (kind, value) pair.
    static let quirksModeConditions: [(String, String)] = [
        ("force-quirks", ""),
        ("name-not-html", ""),
        ("pub-eq", "-//W3O//DTD W3 HTML Strict 3.0//EN//"),
        ("pub-eq", "-/W3C/DTD HTML 4.0 Transitional/EN"),
        ("pub-eq", "HTML"),
        ("sys-eq", "http://www.ibm.com/data/dtd/v11/ibmxhtml1-transitional.dtd"),
        ("pub-starts", "+//Silmaril//dtd html Pro v0r11 19970101//"),
        ("pub-starts", "-//AS//DTD HTML 3.0 asWedit + extensions//"),
        ("pub-starts", "-//AdvaSoft Ltd//DTD HTML 3.0 asWedit + extensions//"),
        ("pub-starts", "-//IETF//DTD HTML 2.0 Level 1//"),
        ("pub-starts", "-//IETF//DTD HTML 2.0 Level 2//"),
        ("pub-starts", "-//IETF//DTD HTML 2.0 Strict Level 1//"),
        ("pub-starts", "-//IETF//DTD HTML 2.0 Strict Level 2//"),
        ("pub-starts", "-//IETF//DTD HTML 2.0 Strict//"),
        ("pub-starts", "-//IETF//DTD HTML 2.0//"),
        ("pub-starts", "-//IETF//DTD HTML 2.1E//"),
        ("pub-starts", "-//IETF//DTD HTML 3.0//"),
        ("pub-starts", "-//IETF//DTD HTML 3.2 Final//"),
        ("pub-starts", "-//IETF//DTD HTML 3.2//"),
        ("pub-starts", "-//IETF//DTD HTML 3//"),
        ("pub-starts", "-//IETF//DTD HTML Level 0//"),
        ("pub-starts", "-//IETF//DTD HTML Level 1//"),
        ("pub-starts", "-//IETF//DTD HTML Level 2//"),
        ("pub-starts", "-//IETF//DTD HTML Level 3//"),
        ("pub-starts", "-//IETF//DTD HTML 2.0 Level 1 Frameset//"),
        ("pub-starts", "-//IETF//DTD HTML 2.0 Extended//"),
        ("pub-starts", "-//IETF//DTD HTML 3.0//"),
        ("pub-starts", "-//IETF//DTD HTML 3.2 Final//"),
        ("pub-starts", "-//IETF//DTD HTML 3.2//"),
        ("pub-starts", "-//IETF//DTD HTML 3//"),
        ("pub-starts", "-//IETF//DTD HR 3//"),
        ("pub-starts", "-//SoftQuad//DTD HoTMetaL PRO 4.0//"),
        ("pub-starts", "-//IETF//DTD HTML 2.0 Strict Level 1//"),
        ("pub-starts", "-//IETF//DTD HTML 2.0 Strict Level 2//"),
        ("pub-starts", "-//IETF//DTD HTML 2.0 Strict//"),
        ("pub-starts", "-//IETF//DTD HTML 2.0//"),
        ("pub-starts", "-//IETF//DTD HTML 2.1E//"),
        ("pub-starts", "-//O'Reilly and Associates//DTD HTML Extended Relaxed 1.0//"),
        ("pub-starts", "-//SQ//DTD HTML 2.0 HoTMetaL + extensions//"),
        ("pub-starts", "-//SoftQuad Software//DTD HoTMetaL PRO 6.0::19990601::extensions to HTML 4.0//"),
        ("pub-starts", "-//SoftQuad//DTD HoTMetaL PRO 4.0::19971010::extensions to HTML 4.0//"),
        ("pub-starts", "-//Spyglass//DTD HTML 2.0 Extended//"),
        ("pub-starts", "-//Sun Microsystems Corp.//DTD HotJava HTML//"),
        ("pub-starts", "-//Sun Microsystems Corp.//DTD HotJava Strict HTML//"),
        ("pub-starts", "-//W3C//DTD HTML 3 1995-03-24//"),
        ("pub-starts", "-//W3C//DTD HTML 3.2 Draft//"),
        ("pub-starts", "-//W3C//DTD HTML 3.2 Final//"),
        ("pub-starts", "-//W3C//DTD HTML 3.2//"),
        ("pub-starts", "-//W3C//DTD HTML 3.2S Draft//"),
        ("pub-starts", "-//W3C//DTD HTML 4.0 Frameset//"),
        ("pub-starts", "-//W3C//DTD HTML 4.0 Transitional//"),
        ("pub-starts", "-//W3C//DTD HTML Experimental 19960712//"),
        ("pub-starts", "-//W3C//DTD HTML Experimental 970421//"),
        ("pub-starts", "-//W3C//DTD W3 HTML//"),
        ("pub-starts", "-//W3O//DTD W3 HTML 3.0//"),
        ("pub-starts", "-//WebTechs//DTD Mozilla HTML 2.0//"),
        ("pub-starts", "-//WebTechs//DTD Mozilla HTML//"),
        ("sys-missing-pub-starts", "-//W3C//DTD HTML 4.01 Frameset//"),
        ("sys-missing-pub-starts", "-//W3C//DTD HTML 4.01 Transitional//"),
    ]

    /// Whether the given doctype token puts the Document in quirks mode
    /// (§13.2.6.4.3.2). `forceQuirks` is the token's force-quirks flag.
    static func isQuirksMode(name: String?, publicID: String?, systemID: String?,
                             forceQuirks: Bool) -> Bool {
        if forceQuirks { return true }
        if name != "html" { return true }
        for (kind, value) in quirksModeConditions {
            switch kind {
            case "pub-eq":
                if publicID?.lowercased() == value.lowercased() { return true }
            case "pub-starts":
                if let pub = publicID, pub.lowercased().hasPrefix(value.lowercased()) { return true }
            case "sys-eq":
                if systemID == value { return true }
            case "sys-starts":
                if let sys = systemID, sys.hasPrefix(value) { return true }
            case "sys-missing-pub-starts":
                if (systemID == nil || systemID?.isEmpty == true),
                   let pub = publicID, pub.lowercased().hasPrefix(value.lowercased()) { return true }
            default:
                break
            }
        }
        return false
    }
}
