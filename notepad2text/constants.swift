/*
    notepad2text
    constants.swift

    Copyright © 2026 Tony Smith. All rights reserved.

    MIT License
    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.
*/

import Foundation


public struct PROTEXT {

    /*
     ASCII codes the Notepad reserves for operational use.
     These are the gaps in the NC100's symbol insertion screen (hold SYMBOL and hit MENU).
     That said. `0x05` is both code and symbol: if it is followed by `0x9F`, Protext treats
     that is value `0x05` in its character set (see p.201 of the manual). However, other
     characters with the other values listed below do not seem to have `0x05` escape
     equivalents.
     */
    public struct CODES {

        static let UNKNOWN_01: UInt8                = 0x00
        static let FORMAT: UInt8                    = 0x05      // This is essentially 'escape'
        static let UNKNOWN_02: UInt8                = 0x07
        static let UNKNOWN_03: UInt8                = 0x08
        static let TAB: UInt8                       = 0x09
        static let LF: UInt8                        = 0x0A      // Not used alone, but always preceeded by `CR` (0x0D)
        static let UNKNOWN_05: UInt8                = 0x0C
        static let CR: UInt8                        = 0x0D      // I'm not sure why the following need a prefix, but it's used
        static let END_OF_FILE: UInt8               = 0x1A
        static let END: UInt8                       = 0xFF
    }

    /*
     Codes that follow the `FORMAT` code above.
     Most are format markers, but a couple (maybe more) are
     escaped characters. The value of these doesn't appear to follow
     any kind of logic: `0x05` (club) escapes to `0x9F,
     but `0x1A` (right arrow) escapes to `0x1A`.
     */
    public struct FORMATS {

        static let CHAR_1A: UInt8                   = 0x1A      // Proxy for Ascii code 0x1A
        //                                          = 0x80-89     Internal only text markers not saved to disk
        //                                          = 0x8B-8C     Internal only block markers not saved to disk
        static let SOFT_SPACE: UInt8                = 0x90
        static let NON_BREAK_SPACE: UInt8           = 0x91      // FROM Protext AMSDOS
        //                                          = 0x92-9E      UNUSED?
        static let CHAR_05: UInt8                   = 0x9F      // Proxy for Ascii code 0x05
        //                                          = 0xA0-DF      UNUSED?
        //                                          = 0xE0         Reset printer control code `@`
        //                                          = 0xE1         User-definable printer style code
        static let BOLD: UInt8                      = 0xE2
        static let CONDENSED: UInt8                 = 0xE3
        static let DOUBLE: UInt8                    = 0xE4      // Double-strike printer style code
        static let ELITE: UInt8                     = 0xE5      // Elite text printing style code
        //                                          = 0xE6-E8      Font-change printer control codes
        static let ITALIC: UInt8                    = 0xE9
        //                                          = 0xEA-EB      User-definable printer style codes
        static let ENLARGED: UInt8                  = 0xEC
        //                                          = 0xED         User-definable printer style code
        static let PICA: UInt8                      = 0xEE      // Pica (normal) printing style code
        //                                          = 0xEF         User-definable printer style code
        static let PROPORTIONAL: UInt8              = 0xF0      // Proportional text printing style code
        static let QUALITY: UInt8                   = 0xF1      // Near-letter quality printing style code
        //                                          = 0xF2         User-definable printer style code
        static let SUBSCRIPT: UInt8                 = 0xF3
        static let SUPERSCRIPT: UInt8               = 0xF4
        static let UNDERLINE: UInt8                 = 0xF5
        //                                          = 0xF6-FF      User-definable printer style codes
    }

    /*
     Codes that follow the `CRS` code above
     */
    public struct CR {

        static let HARD: UInt8                      = 0x0A
        static let SOFT: UInt8                      = 0x8A
    }

    static let HARD_CR: [UInt8]                     = [CODES.CR, CR.HARD]

    /*
     The indices of values in the formatting record
     */
    public struct INDEX {

        static let BOLD                             = 0
        static let ITALIC                           = 1
        static let UNDERLINE                        = 2
        static let SUBSCRIPT                        = 3
        static let SUPERSCRIPT                      = 4
        static let ENLARGED                         = 5
    }

    // This needs to match the number of members above
    static let INDEX_COUNT                          = 6

    /* These are the NC100 characters outside of the standard ASCII bounds of 32-127, though
       value 127 is a special character so is included here.
     */
    static let NC100_SYMBOLS: [String] = [
        // DINGBATS (KIND OF 0-31)
        "########", "\u{263A}", "\u{263B}", "\u{2665}", "\u{2666}", "\u{2663}", "\u{2660}", "\u{25CF}",
        "\u{25D8}", "\u{25CB}", "\u{25A0}", "\u{2642}", "\u{2640}", "\u{2669}", "\u{266C}", "\u{2735}",
        "\u{25B6}", "\u{25C0}", "\u{2195}", "\u{203C}", "\u{00B6}", "\u{00A7}", "\u{2014}", "\u{21A8}",
        "\u{2191}", "\u{2193}", "\u{2192}", "\u{2190}", "\u{2515}", "\u{2194}", "\u{25B2}", "\u{25BC}",
        // HOUSE SYMBOL (127)
        "\u{2302}",
        // DIACRITICALS (128+)
        "C\u{0327}", "U\u{0308}", "e\u{0301}", "a\u{0302}", "a\u{0308}", "a\u{0300}", "a\u{030A}", "c\u{0327}",
        "e\u{0302}", "e\u{0308}", "e\u{0300}", "i\u{0308}", "i\u{0302}", "i\u{0300}", "A\u{0308}", "A\u{030A}",
        "E\u{0301}", "e\u{C3A6}", "e\u{C386}", "o\u{0302}", "o\u{0308}", "o\u{0300}", "U\u{0302}", "U\u{0300}",
        "y\u{0308}", "O\u{0308}", "U\u{0308}", "\u{C3B8}", "\u{00A3}", "\u{C398}", "\u{20A7}", "U\u{0192}",
        "a\u{0301}", "i\u{0301}", "o\u{0301}", "u\u{0301}", "n\u{0303}", "N\u{0303}", "a\u{0320}", "0\u{0320}",
        // SHAPES AND BOX CONNECTORS
        "\u{C2BF}", "\u{250C}", "\u{2510}", "\u{C2BD}", "\u{00BC}", "\u{0021}", "\u{C2AB}", "\u{C2BB}",
        "\u{25A4}", "\u{25A5}", "\u{25A7}", "\u{2502}", "\u{2524}", "\u{2525}", "\u{2528}", "\u{2512}",
        "\u{2511}", "\u{252B}", "\u{2503}", "\u{2513}", "\u{251B}", "\u{251A}", "\u{2519}", "\u{2510}",
        "\u{2514}", "\u{2534}", "\u{252C}", "\u{251C}", "\u{2500}", "\u{253C}", "\u{251D}", "\u{2520}",
        "\u{2517}", "\u{250F}", "\u{253B}", "\u{2533}", "\u{2523}", "\u{2501}", "\u{254B}", "\u{2537}",
        "\u{2538}", "\u{252F}", "\u{2530}", "\u{2516}", "\u{2515}", "\u{250D}", "\u{250E}", "\u{2542}",
        "\u{253F}", "\u{2518}", "\u{250C}", "\u{25A9}", "\u{2B13}", "\u{25E7}", "\u{25E8}", "\u{2B12}",
        // GREEK AND MATHS
        "\u{03B1}", "\u{03B2}", "\u{0393}", "\u{03C0}", "\u{03A3}", "\u{03C3}", "\u{03BC}", "\u{03C4}",
        "\u{03A6}", "\u{03B8}", "\u{03A9}", "\u{03B4}", "\u{221E}", "\u{03A8}", "\u{03B5}", "\u{25E0}",
        "\u{2261}", "\u{00B1}", "\u{2265}", "\u{2264}", "\u{2320}", "\u{2321}", "\u{00F7}", "\u{2248}",
        "\u{00B0}", "\u{26AB}", "\u{26AC}", "\u{221A}", "\u{207F}", "\u{00B2}", "\u{2501}", " "
    ]

    /*
     These are seven ASCII values that are reserved as control codes by Protext. Not all of these
     are actually used, mind you...
     */
    static let EXCLUDED_LOW_CODES: Set<UInt8> = [0x00, 0x07, 0x08, 0x09, 0x0A, 0x0C, 0x0D]

    /**
     ASCII substitutes for common characters in modern documents that the NC100 lacks, such as
     curly quotes, ellipses, spaces and various dashes.
     */
    static let SUBSTITUTES: [Character: String] = [
        "\u{2018}": "'",
        "\u{2019}": "'",
        "\u{201A}": "'",
        "\u{2032}": "'",
        "\u{201C}": "\"",
        "\u{201D}": "\"",
        "\u{201E}": "\"",
        "\u{2033}": "\"",
        "\u{2013}": "-",
        "\u{2010}": "-",
        "\u{2011}": "-",
        "\u{2212}": "-",
        "\u{2026}": "...",
        "\u{00A0}": " ",
        "\u{2009}": " ",
        "\u{202F}": " "
    ]

    /**
     Map NC100 characters to their codes, by inverting the Protext-to-UTF-8 table.

     Where a character appears more than once, the lowest code is used. Low codes with control
     meanings in Protext (tab, CR, LF) or which the NC100 does not appear to store are excluded,
     as are 0x00 (placeholder) and 0xFF (the end marker).
     */
    static let NC100_CODES: [Character: UInt8] = {

        var codes: [Character: UInt8] = [:]
        let symbols = PROTEXT.NC100_SYMBOLS

        for index in 0..<32 where !PROTEXT.EXCLUDED_LOW_CODES.contains(UInt8(index)) {
            if let character = NC100.singleCharacter(symbols[index]), codes[character] == nil {
                codes[character] = UInt8(index)
            }
        }

        // Table indices 32 onwards map to codes 127 onwards
        for index in 32..<symbols.count {
            let code = index + 95
            if code < 0xFF, let character = NC100.singleCharacter(symbols[index]), codes[character] == nil {
                codes[character] = UInt8(code)
            }
        }

        return codes
    }()
}

