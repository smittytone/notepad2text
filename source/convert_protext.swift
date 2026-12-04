/*
    notepad2text
    convert_protext.swift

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
import Clicore


public struct NC100 {

    /**
     Convert an NC100 Protext file to plain text or Markdown.

     - Parameters:
        - fileData: The loaded Protext file.
        - settings: Conversion settings.

    - Returns: A Result comprising the converted string (success) or a ProcessError (failure).
     */
    public static func convertProtext(_ fileData: Data, _ settings: Settings) -> StringResult {

        let wordData = [UInt8](fileData)
        let length = wordData.count

        var index = 0
        var byte: UInt8 = 0
        var convertedText = ""
        var formats: [UInt8] = Array(repeating: 0, count: PROTEXT.INDEX_COUNT)
        var emphasis = MarkdownEmphasis()

        // Add text to the output. For Markdown, first bring the emphasis markers up to date:
        // they're only written when there's visible text for them to apply to
        func output(_ text: String) {
            if settings.returnMarkdown && !text.isEmpty {
                emphasis.closeUnwanted(&convertedText)
                if text.contains(where: { !$0.isWhitespace }) {
                    emphasis.openWanted(&convertedText)
                }
            }

            convertedText += text
        }

        while index < length {
            byte = wordData[index]
            index += 1
            switch byte {
                case PROTEXT.CODES.FORMAT:
                    // Read the next byte to determine the kind
                    // of formatting to detect and apply
                    let postByte = wordData[index]
                    index += 1
                    if settings.returnMarkdown {
                        let atLineStart = convertedText.isEmpty || convertedText.hasSuffix("\n")
                        let (result, formattingText) = convertFormatByte(postByte, &formats, &emphasis, atLineStart)
                        if formattingText == "# " {
                            // Heading markers must precede any emphasis markers, so bypass `output()`
                            convertedText += formattingText
                        } else {
                            output(formattingText)
                        }

                        if !result {
                            Stdio.reportWarning("\(String(format: "Unknown code found (%02x) at %d", arguments: [postByte, index]))")
                        }
                    } else {
                        output(convertSymbolByte(postByte, index))
                    }
                    continue
                case PROTEXT.CODES.CR:
                    // Read the next byte for the type of CR it is:
                    // either soft (ignore) or hard (use).
                    byte = wordData[index]
                    index += 1
                    if byte == PROTEXT.CR.HARD {
                        // Markdown emphasis can't span paragraphs, so close it here.
                        // It will be reopened on the next line if it's still wanted
                        emphasis.closeAll(&convertedText)
                        convertedText += "\n"
                    }
                    continue
                case PROTEXT.CODES.END_OF_FILE:
                    // Ignore these characters
                    continue
                case PROTEXT.CODES.TAB:
                    output("    ")
                default:
                    // Convert Protext extended ASCII to a string character, or
                    // just output the value as a plain character
                    if byte < 32 || byte > 126 {
                        output(outputSpecial(byte))
                    } else {
                        output(String(format: "%c", byte))
                    }
            }
        }

        emphasis.closeAll(&convertedText)
        return .success(convertedText)
    }


    /**
     When outputting to plain text, we still need to track Protext-escaped characters,
     which we do here. This list may grow as more such escaped characters are
     discovered.

     - Parameters:
        - symbolCode: The post-byte character code.
        - index:      Where in the source text the character is located.

     - Returns: The escaped character as a String.
     */
    private static func convertSymbolByte(_ symbolCode: UInt8, _ index: Int) -> String {

        switch symbolCode {
            case PROTEXT.FORMATS.CHAR_05:
                return outputSpecial(0x05)
            case PROTEXT.FORMATS.CHAR_1A:
                return outputSpecial(0x1A)
            case PROTEXT.FORMATS.BOLD,
                 PROTEXT.FORMATS.ITALIC,
                 PROTEXT.FORMATS.ENLARGED,
                 PROTEXT.FORMATS.UNDERLINE,
                 PROTEXT.FORMATS.SUBSCRIPT,
                 PROTEXT.FORMATS.SUPERSCRIPT,
                 PROTEXT.FORMATS.CONDENSED,
                 PROTEXT.FORMATS.SOFT_SPACE,
                 PROTEXT.FORMATS.NON_BREAK_SPACE,
                 PROTEXT.FORMATS.PICA,
                 PROTEXT.FORMATS.ELITE,
                 PROTEXT.FORMATS.PROPORTIONAL,
                 PROTEXT.FORMATS.DOUBLE,
                 PROTEXT.FORMATS.QUALITY:
                // Known formats have no plain-text equivalent
                return ""
            default:
                Stdio.reportWarning("\(String(format: "Unknown code found (%02x) at %d", arguments: [symbolCode, index]))")
                return ""
        }
    }


    /**
     Handle Protext's character-level format codes. Some are paired, e.g., for bold text, others are
     escapes for characters whose Ascii values have important alternative meanings.

     - Parameters:
        - formatCode:  The post-byte format indicator.
        - formats:     The record of the state of open/closed paired tags.
        - emphasis:    The record of the Markdown emphasis to apply to subsequent text.
        - atLineStart: `true` if the code appears at the start of a line.

    - Returns: A tuple containing:
        - Whether the operation encountered a known code.
        - The text, if any, to append to the decoded file data.
     */
    private static func convertFormatByte(_ formatCode: UInt8, _ formats: inout [UInt8], _ emphasis: inout MarkdownEmphasis, _ atLineStart: Bool) -> (Bool, String) {

        // Emphasis markers are not output here, but recorded and written when text
        // follows, so that they can be nested correctly (see `MarkdownEmphasis`).
        // Real Bold and mid-line Enlarged text both appear as Markdown bold
        defer {
            emphasis.set(MarkdownEmphasis.BOLD, isBold(formats))
            emphasis.set(MarkdownEmphasis.ITALIC, formats[PROTEXT.INDEX.ITALIC] == 1)
        }

        switch formatCode {
            // Supported formats (i.e., Markdown compatible).
            // Bold and Italic toggle between open (1) and closed (0)
            case PROTEXT.FORMATS.BOLD:
                formats[PROTEXT.INDEX.BOLD] ^= 1
            case PROTEXT.FORMATS.ITALIC:
                formats[PROTEXT.INDEX.ITALIC] ^= 1
            case PROTEXT.FORMATS.ENLARGED:
                // Enlarged text becomes a heading only at the start of a line, because Markdown
                // doesn't recognise `#` anywhere else. Mid-line, it falls back to bold.
                // Tracker: 0 = closed, 1 = open as a heading, 2 = open as bold
                switch formats[PROTEXT.INDEX.ENLARGED] {
                    case 1:
                        // Headings have no closing marker
                        formats[PROTEXT.INDEX.ENLARGED] = 0
                        return (true, "")
                    case 2:
                        formats[PROTEXT.INDEX.ENLARGED] = 0
                    default:
                        if atLineStart {
                            formats[PROTEXT.INDEX.ENLARGED] = 1
                            return (true, "# ")
                        }

                        formats[PROTEXT.INDEX.ENLARGED] = 2
                }
            // Unsupported formats and single-character escapes
            case PROTEXT.FORMATS.UNDERLINE,
                 PROTEXT.FORMATS.SUBSCRIPT,
                 PROTEXT.FORMATS.SUPERSCRIPT,
                 PROTEXT.FORMATS.CONDENSED,
                 PROTEXT.FORMATS.SOFT_SPACE,
                 PROTEXT.FORMATS.NON_BREAK_SPACE,
                 PROTEXT.FORMATS.PICA,
                 PROTEXT.FORMATS.ELITE,
                 PROTEXT.FORMATS.PROPORTIONAL,
                 PROTEXT.FORMATS.DOUBLE,
                 PROTEXT.FORMATS.QUALITY:
                return (true, "")
            case PROTEXT.FORMATS.CHAR_05:
                return (true, outputSpecial(0x05))
            case PROTEXT.FORMATS.CHAR_1A:
                return (true, outputSpecial(0x1A))
            default:
                // An unknown format code has been found
                return (false, "")
        }

        return (true, "")
    }


    /**
     Determine whether text is currently rendered as Markdown bold, either because
     Bold is open or because Enlarged is open mid-line.

     - Parameters:
        - formats: The record of the state of open/closed paired tags.

     - Returns: `true` if the tag is Bold, otherwise `false`.
     */
    private static func isBold(_ formats: [UInt8]) -> Bool {

        return formats[PROTEXT.INDEX.BOLD] == 1 || formats[PROTEXT.INDEX.ENLARGED] == 2
    }


    /**
     For a given ASCII code, return its assiged character as a UTF-8 entity.

     This covers values 0-31 and 127-255.

     - Parameters:
        - code: The ASII value.

     - Returns: The UTF-8 byte sequence as a String.
     */
    private static func outputSpecial(_ code: UInt8) -> String {

        guard code < 32 || code >= 127 else { return "" }
        let index: Int = code < 32 ? Int(code) : Int(code) - 95
        return PROTEXT.NC100_SYMBOLS[index]
    }

}
