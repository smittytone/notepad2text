/*
    notepad2text
    convert_text.swift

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


extension NC100 {

    /**
     Convert UTF-8 Markdown or plain text to Protext.

     Plain text is handled as Markdown that contains no formatting. Each source line becomes a
     Protext paragraph (i.e., it is terminated with a hard CR). The following Markdown is converted:

     - Bold and italic text become Protext Bold and Italic.
     - Level 1-6 ATX headings become Protext Enlarged text.
     - Bullet list items become `* ` paragraphs, inset four spaces per level of nesting.
     - Numbered list items become `n. ` paragraphs, inset as above and renumbered in sequence.

     All other Markdown formatting is removed, leaving only its text content.

     - Parameters:
        - fileData: The source file's bytes.
        - settings: Conversion preferences.

     - Returns: The Protext file data, or an error.
     */
    public static func convertText(_ fileData: Data, _ settings: Settings) -> DataResult {

        guard var text = String(data: fileData, encoding: .utf8) else {
            return .failure(ProcessError(code: .fileNotUTF8))
        }

        // Remove any byte-order mark and normalise line endings
        if text.hasPrefix("\u{FEFF}") {
            text.removeFirst()
        }

        text = text.normalised
        var lines = text.components(separatedBy: "\n")
        if lines.last == "" {
            lines.removeLast()
        }

        var protextData: [UInt8] = []
        var unmapped: Set<Character> = []
        var lists: [ListLevel] = []
        var fence: String? = nil
        var previousLineWasListText = false

        for line in lines {
            var (indent, content) = splitIndent(Substring(line))

            // Output the content of fenced code blocks verbatim, but drop the fences
            if let openingFence = fence {
                if indent < 4 && content.hasPrefix(openingFence) && content.trimmingCharacters(in: .whitespaces).allSatisfy({ $0 == openingFence.first }) {
                    fence = nil
                } else {
                    protextData += encodeText(line, &unmapped) + PROTEXT.HARD_CR
                }

                continue
            }

            // Strip blockquote markers
            var body = line
            while indent < 4 && content.hasPrefix(">") {
                content = content.dropFirst()
                if content.hasPrefix(" ") {
                    content = content.dropFirst()
                }

                let (quoteIndent, quoteContent) = splitIndent(content)
                indent += quoteIndent
                content = quoteContent
                body = String(content)
            }

            // Blank lines are retained as empty paragraphs. They don't end lists,
            // because Markdown lists may contain blank lines between items
            if content.isEmpty {
                protextData += PROTEXT.HARD_CR
                previousLineWasListText = false
                continue
            }

            // Fenced code block start
            if let openingFence = parseFence(content, indent) {
                endLists(&lists, indent)
                fence = openingFence
                previousLineWasListText = false
                continue
            }

            // Thematic breaks are retained as literal text
            if isThematicBreak(content, indent) {
                endLists(&lists, indent)
                protextData += encodeText(String(content), &unmapped) + PROTEXT.HARD_CR
                previousLineWasListText = false
                continue
            }

            // Headings become Enlarged text
            if let heading = parseHeading(content, indent) {
                endLists(&lists, indent)
                protextData += formatCode(PROTEXT.FORMATS.ENLARGED)
                protextData += encodeInline(heading, &unmapped)
                protextData += formatCode(PROTEXT.FORMATS.ENLARGED)
                protextData += PROTEXT.HARD_CR
                previousLineWasListText = false
                continue
            }

            // Link reference definitions are dropped
            if isReferenceDefinition(content, indent) {
                continue
            }

            // List items
            if let item = parseListItem(content, indent) {
                addListItem(item, &lists)
                if let level = lists.last {
                    let marker = level.ordered ? "\(level.number)\(level.delimiter) " : "* "
                    let inset = String(repeating: " ", count: 4 * (lists.count - 1))
                    protextData += encodeText(inset + marker, &unmapped)
                    protextData += encodeInline(item.content, &unmapped)
                    protextData += PROTEXT.HARD_CR
                }

                previousLineWasListText = true
                continue
            }

            // Paragraph text. If it follows list text immediately, it's a (lazy) continuation of the
            // current list item; otherwise end any list whose content it is not indented within
            if !previousLineWasListText {
                endLists(&lists, indent)
            }

            if let level = lists.last {
                // Inset continuation text to align it with the list item's text
                let inset = String(repeating: " ", count: 4 * (lists.count - 1) + level.markerWidth)
                protextData += encodeText(inset, &unmapped)
                protextData += encodeInline(String(content), &unmapped)
                previousLineWasListText = true
            } else {
                // Retain leading whitespace, as this may be significant in plain text
                protextData += encodeInline(body, &unmapped)
            }

            protextData += PROTEXT.HARD_CR
        }

        if !unmapped.isEmpty {
            let characters = unmapped.map { String($0) }.sorted().joined(separator: " ")
            Stdio.reportWarning("The following characters are not supported by the NC100 and have been replaced with `?`: \(characters)")
        }

        // Mark the end of the document and pad it out to a 128-byte boundary, as seen in NC100-generated files
        protextData.append(PROTEXT.CODES.END_OF_FILE)
        let remainder = protextData.count % 128
        if remainder > 0 {
            protextData += [UInt8](repeating: PROTEXT.CODES.END_OF_FILE, count: 128 - remainder)
        }

        return .success(Data(protextData))
    }


    // MARK: - Block-level Parsing

    /**
     Separate a line's leading whitespace from its content.

     - Parameters:
        - line: The source line.

     - Returns: The width of the leading whitespace, with tabs expanded to four-column stops, and the remaining content.
     */
    private static func splitIndent(_ line: Substring) -> (Int, Substring) {

        var width = 0
        var index = line.startIndex
        while index < line.endIndex {
            if line[index] == " " {
                width += 1
            } else if line[index] == "\t" {
                width += 4 - (width % 4)
            } else {
                break
            }

            index = line.index(after: index)
        }

        return (width, line[index...])
    }


    /**
     Check for the opening line of a fenced code block, ie. three or more backticks or tildes.

     - Returns: The fence characters, or `nil` if the line is not a fence.
     */
    private static func parseFence(_ content: Substring, _ indent: Int) -> String? {

        guard indent < 4, let marker = content.first, marker == "`" || marker == "~" else { return nil }
        let fence = content.prefix(while: { $0 == marker })
        guard fence.count >= 3 else { return nil }

        // Backtick fences' info strings may not contain backticks
        if marker == "`" && content.dropFirst(fence.count).contains("`") {
            return nil
        }

        return String(fence)
    }


    /**
     Check for a thematic break, ie. three or more `-`, `*` or `_` characters, optionally space separated.
     */
    private static func isThematicBreak(_ content: Substring, _ indent: Int) -> Bool {

        guard indent < 4, let marker = content.first, "-*_".contains(marker) else { return false }
        let characters = content.filter { $0 != " " && $0 != "\t" }
        return characters.count >= 3 && characters.allSatisfy { $0 == marker }
    }


    /**
     Check for an ATX heading (levels 1-6).

     - Returns: The heading's text, with markers removed, or `nil` if the line is not a heading.
     */
    private static func parseHeading(_ content: Substring, _ indent: Int) -> String? {

        guard indent < 4 else { return nil }
        let hashes = content.prefix(while: { $0 == "#" })
        guard hashes.count >= 1 && hashes.count <= 6 else { return nil }

        var heading = content.dropFirst(hashes.count)
        guard heading.isEmpty || heading.first == " " || heading.first == "\t" else { return nil }

        // Remove any optional closing sequence of hashes
        heading = heading.trimmingCharacters(in: .whitespaces)[...]
        let closing = heading.reversed().prefix(while: { $0 == "#" })
        if closing.count == heading.count {
            heading = ""
        } else if closing.count > 0 {
            let remainder = heading.dropLast(closing.count)
            if remainder.last == " " || remainder.last == "\t" {
                heading = remainder
            }
        }

        return heading.trimmingCharacters(in: .whitespaces)
    }


    /**
     Check for a link reference definition, eg. `[label]: https://example.com`.
     */
    private static func isReferenceDefinition(_ content: Substring, _ indent: Int) -> Bool {

        guard indent < 4, content.hasPrefix("["), let close = content.range(of: "]:") else { return false }
        let label = content[content.index(after: content.startIndex)..<close.lowerBound]
        let destination = content[close.upperBound...].trimmingCharacters(in: .whitespaces)
        return !label.isEmpty && !label.contains("[") && !label.contains("]") && !destination.isEmpty
    }


    /**
     Check for a bullet (`-`, `*`, `+`) or numbered (`1.`, `1)`) list item.

     - Returns: The parsed item, or `nil` if the line is not a list item.
     */
    private static func parseListItem(_ content: Substring, _ indent: Int) -> ListItem? {

        var ordered = false
        var number = 0
        var marker: Substring

        if let first = content.first, "-*+".contains(first) {
            marker = content.prefix(1)
        } else {
            let digits = content.prefix(while: { $0.isASCII && $0.isNumber })
            guard digits.count >= 1 && digits.count <= 9, let value = Int(digits) else { return nil }
            let afterDigits = content.dropFirst(digits.count)
            guard let delimiter = afterDigits.first, delimiter == "." || delimiter == ")" else { return nil }
            ordered = true
            number = value
            marker = content.prefix(digits.count + 1)
        }

        // The marker must be followed by whitespace or the end of the line
        let afterMarker = content.dropFirst(marker.count)
        guard afterMarker.isEmpty || afterMarker.first == " " || afterMarker.first == "\t" else { return nil }

        let (gap, text) = splitIndent(afterMarker)
        return ListItem(indent: indent,
                        contentIndent: indent + marker.count + max(gap, 1),
                        ordered: ordered,
                        delimiter: marker.last ?? "*",
                        number: number,
                        content: String(text))
    }


    /**
     Update the list nesting record for a new list item, numbering it if it's part of an ordered list.

     The first item in an ordered list sets the start number; the numbers of subsequent items
     are ignored and calculated instead, so `1.`, `1.`, `1.` becomes `1.`, `2.`, `3.`.
     */
    private static func addListItem(_ item: ListItem, _ lists: inout [ListLevel]) {

        // End any lists nested more deeply than this item
        while let last = lists.last, last.indent > item.indent {
            lists.removeLast()
        }

        if let last = lists.last, item.indent < last.contentIndent {
            // A sibling of the previous item: continue its list if it's of the same kind,
            // otherwise a new list starts at this level
            let index = lists.count - 1
            if last.ordered == item.ordered && last.delimiter == item.delimiter {
                lists[index].number += 1
                lists[index].indent = item.indent
                lists[index].contentIndent = item.contentIndent
                return
            }

            lists.removeLast()
        }

        // The first item of a new list, possibly nested in the previous item
        lists.append(ListLevel(indent: item.indent,
                               contentIndent: item.contentIndent,
                               ordered: item.ordered,
                               delimiter: item.delimiter,
                               number: item.number))
    }


    /**
     End any lists whose items' content a line at the given indent does not fall within.
     */
    private static func endLists(_ lists: inout [ListLevel], _ indent: Int) {

        while let last = lists.last, last.contentIndent > indent {
            lists.removeLast()
        }
    }


    // MARK: - Inline Parsing

    /**
     Convert a line of Markdown text to Protext, applying Bold and Italic formatting and removing
     all other inline Markdown formatting.
     */
    private static func encodeInline(_ text: String, _ unmapped: inout Set<Character>) -> [UInt8] {

        var tokens = tokenise(Array(text))
        matchEmphasis(&tokens)

        var bytes: [UInt8] = []
        for token in tokens {
            if let delimiter = token.delimiter {
                for code in token.closeCodes {
                    bytes += formatCode(code)
                }

                bytes += encodeText(String(repeating: delimiter, count: token.count), &unmapped)

                for code in token.openCodes {
                    bytes += formatCode(code)
                }
            } else {
                bytes += encodeText(token.text, &unmapped)
            }
        }

        return bytes
    }


    /**
     Break a line of Markdown into text and emphasis delimiter tokens. Code spans, links, images,
     autolinks, HTML tags, strikethrough and backslash escapes are resolved to their text content.
     */
    private static func tokenise(_ chars: [Character]) -> [InlineToken] {

        var tokens: [InlineToken] = []
        var index = 0

        // Add literal text, merging it with any preceding text token
        func addText(_ text: String) {
            if let last = tokens.last, last.delimiter == nil {
                tokens[tokens.count - 1].text += text
            } else {
                tokens.append(InlineToken(text: text))
            }
        }

        while index < chars.count {
            let char = chars[index]
            switch char {
                case "\\":
                    // Backslash escapes for ASCII punctuation
                    if index + 1 < chars.count, chars[index + 1].isASCII, chars[index + 1].isPunctuation || chars[index + 1].isSymbol {
                        addText(String(chars[index + 1]))
                        index += 2
                    } else {
                        addText("\\")
                        index += 1
                    }
                case "`":
                    // Code spans: output the content verbatim
                    let run = runLength(chars, index)
                    if let close = findBacktickRun(chars, index + run, run) {
                        var code = String(chars[(index + run)..<close])
                        if code.count > 2 && code.hasPrefix(" ") && code.hasSuffix(" ") {
                            code = String(code.dropFirst().dropLast())
                        }

                        addText(code)
                        index = close + run
                    } else {
                        addText(String(repeating: "`", count: run))
                        index += run
                    }
                case "!", "[":
                    // Links and images: retain only the link text or the alt text
                    let start = char == "!" ? index + 1 : index
                    if start < chars.count, chars[start] == "[", let link = parseLink(chars, start) {
                        let (label, end) = link
                        for token in tokenise(label) {
                            if token.delimiter == nil {
                                addText(token.text)
                            } else {
                                tokens.append(token)
                            }
                        }

                        index = end
                    } else {
                        addText(String(char))
                        index += 1
                    }
                case "<":
                    // Autolinks become their URLs; HTML tags are removed
                    if let close = chars[index...].firstIndex(of: ">") {
                        let inner = String(chars[(index + 1)..<close])
                        if isAutolink(inner) {
                            addText(inner)
                            index = close + 1
                            continue
                        } else if isHTMLTag(inner) {
                            index = close + 1
                            continue
                        }
                    }

                    addText("<")
                    index += 1
                case "~":
                    // Strikethrough markers are removed
                    let run = runLength(chars, index)
                    if run != 2 {
                        addText(String(repeating: "~", count: run))
                    }

                    index += run
                case "*", "_":
                    // Emphasis delimiter runs: determine whether they can open and/or close emphasis
                    let run = runLength(chars, index)
                    let before: Character? = index > 0 ? chars[index - 1] : nil
                    let after: Character? = index + run < chars.count ? chars[index + run] : nil
                    let beforeIsSpace = before?.isWhitespace ?? true
                    let afterIsSpace = after?.isWhitespace ?? true
                    let beforeIsPunctuation = before.map { $0.isPunctuation || $0.isSymbol } ?? false
                    let afterIsPunctuation = after.map { $0.isPunctuation || $0.isSymbol } ?? false
                    let leftFlanking = !afterIsSpace && (!afterIsPunctuation || beforeIsSpace || beforeIsPunctuation)
                    let rightFlanking = !beforeIsSpace && (!beforeIsPunctuation || afterIsSpace || afterIsPunctuation)

                    var token = InlineToken(delimiter: char, count: run, originalCount: run)
                    if char == "*" {
                        token.canOpen = leftFlanking
                        token.canClose = rightFlanking
                    } else {
                        // Underscores may not emphasise within words, eg. `snake_case_name`
                        token.canOpen = leftFlanking && (!rightFlanking || beforeIsPunctuation)
                        token.canClose = rightFlanking && (!leftFlanking || afterIsPunctuation)
                    }

                    tokens.append(token)
                    index += run
                default:
                    addText(String(char))
                    index += 1
            }
        }

        return tokens
    }


    /**
     Pair emphasis delimiter runs, following CommonMark's rules in simplified form: a run of
     two or more delimiters on both sides marks Bold, a single delimiter marks Italic.
     */
    private static func matchEmphasis(_ tokens: inout [InlineToken]) {

        var closerIndex = 0
        while closerIndex < tokens.count {
            let closer = tokens[closerIndex]
            guard let delimiter = closer.delimiter, closer.canClose, closer.count > 0 else {
                closerIndex += 1
                continue
            }

            // Look back for the nearest matching opener
            var openerIndex: Int? = nil
            var index = closerIndex - 1
            while index >= 0 {
                let opener = tokens[index]
                if opener.delimiter == delimiter && opener.canOpen && opener.count > 0 {
                    // The 'rule of three' prevents eg. `*foo**bar*` from matching the inner runs
                    let bothFlanking = opener.canClose || closer.canOpen
                    let sum = opener.originalCount + closer.originalCount
                    if !(bothFlanking && sum % 3 == 0 && !(opener.originalCount % 3 == 0 && closer.originalCount % 3 == 0)) {
                        openerIndex = index
                        break
                    }
                }

                index -= 1
            }

            guard let matchIndex = openerIndex else {
                closerIndex += 1
                continue
            }

            let used = tokens[matchIndex].count >= 2 && closer.count >= 2 ? 2 : 1
            let code = used == 2 ? PROTEXT.FORMATS.BOLD : PROTEXT.FORMATS.ITALIC
            tokens[matchIndex].count -= used
            tokens[matchIndex].openCodes.insert(code, at: 0)
            tokens[closerIndex].count -= used
            tokens[closerIndex].closeCodes.append(code)

            // Delimiters between the matched pair can no longer be matched
            for between in (matchIndex + 1)..<closerIndex {
                tokens[between].canOpen = false
                tokens[between].canClose = false
            }

            // Revisit this closer if it has delimiters left over
            if tokens[closerIndex].count == 0 {
                closerIndex += 1
            }
        }
    }


    /**
     Count the run of identical characters starting at the given index.
     */
    private static func runLength(_ chars: [Character], _ start: Int) -> Int {

        var end = start
        while end < chars.count && chars[end] == chars[start] {
            end += 1
        }

        return end - start
    }


    /**
     Find the start of a run of exactly `length` backticks at or after `start`.
     */
    private static func findBacktickRun(_ chars: [Character], _ start: Int, _ length: Int) -> Int? {

        var index = start
        while index < chars.count {
            if chars[index] == "`" {
                let run = runLength(chars, index)
                if run == length {
                    return index
                }

                index += run
            } else {
                index += 1
            }
        }

        return nil
    }


    /**
     Parse an inline link `[text](destination)` or a reference link `[text][label]`, starting at the `[`.

     - Returns: The link text and the index after the link, or `nil` if there is no link at `start`.
     */
    private static func parseLink(_ chars: [Character], _ start: Int) -> ([Character], Int)? {

        guard let labelEnd = findClosing(chars, start, "[", "]"), labelEnd + 1 < chars.count else { return nil }
        let label = Array(chars[(start + 1)..<labelEnd])

        switch chars[labelEnd + 1] {
            case "(":
                guard let end = findClosing(chars, labelEnd + 1, "(", ")") else { return nil }
                return (label, end + 1)
            case "[":
                guard let end = chars[(labelEnd + 1)...].firstIndex(of: "]") else { return nil }
                return (label, end + 1)
            default:
                return nil
        }
    }


    /**
     Find the bracket that closes the one at `start`, allowing for nesting and backslash escapes.
     */
    private static func findClosing(_ chars: [Character], _ start: Int, _ open: Character, _ close: Character) -> Int? {

        var depth = 0
        var index = start
        while index < chars.count {
            switch chars[index] {
                case "\\":
                    index += 1
                case open:
                    depth += 1
                case close:
                    depth -= 1
                    if depth == 0 {
                        return index
                    }
                default:
                    break
            }

            index += 1
        }

        return nil
    }


    /**
     Check for the content of an autolink, eg. `<https://example.com>` or `<user@example.com>`.
     */
    private static func isAutolink(_ inner: String) -> Bool {

        guard !inner.isEmpty, !inner.contains(where: { $0.isWhitespace || $0 == "<" }) else { return false }
        if let colon = inner.firstIndex(of: ":") {
            let scheme = inner[..<colon]
            return scheme.count >= 2 && scheme.first?.isLetter == true && scheme.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "+.-".contains($0)) }
        }

        return inner.contains("@") && !inner.hasPrefix("@") && !inner.hasSuffix("@")
    }


    /**
     Check for the content of an HTML tag, eg. `<br/>`, `</span>`, `<a href="...">` or `<!-- comment -->`.
     */
    private static func isHTMLTag(_ inner: String) -> Bool {

        if inner.hasPrefix("!--") && inner.hasSuffix("--") {
            return true
        }

        let name = inner.hasPrefix("/") ? inner.dropFirst() : inner[...]
        guard let first = name.first, first.isASCII && first.isLetter else { return false }
        let tagName = name.prefix(while: { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") })
        let rest = name.dropFirst(tagName.count)
        return rest.isEmpty || rest == "/" || rest.first == " " || rest.first == "\t"
    }


    // MARK: - Character Encoding

    /**
     Convert a string to Protext bytes, without interpreting any Markdown.
     */
    private static func encodeText(_ text: String, _ unmapped: inout Set<Character>) -> [UInt8] {

        var bytes: [UInt8] = []
        for character in text {
            if let ascii = character.asciiValue, ascii >= 0x20 && ascii < 0x7F {
                bytes.append(ascii)
            } else if character == "\t" {
                bytes.append(PROTEXT.CODES.TAB)
            } else if let encoded = encodeSpecial(character) {
                bytes += encoded
            } else {
                bytes.append(0x3F)
                unmapped.insert(character)
            }
        }

        return bytes
    }


    /**
     Convert a non-ASCII character to its NC100 code, or an ASCII substitute.

     - Returns: The character's Protext bytes, or `nil` if it can't be represented.
     */
    private static func encodeSpecial(_ character: Character) -> [UInt8]? {

        // Remove emoji/text presentation selectors, eg. from `♠︎`
        var stripped = ""
        stripped.unicodeScalars.append(contentsOf: character.unicodeScalars.filter { $0 != "\u{FE0E}" && $0 != "\u{FE0F}" })
        let base = singleCharacter(stripped) ?? character

        // Raw control characters, eg. from text previously converted from Protext, map to
        // the NC100 characters with the same codes
        var nc100Code = PROTEXT.NC100_CODES[base]
        if let ascii = base.asciiValue, ascii < 0x20, !PROTEXT.EXCLUDED_LOW_CODES.contains(ascii) {
            nc100Code = ascii
        }

        if let code = nc100Code {
            // Codes that Protext uses as markers must be escaped
            switch code {
                case PROTEXT.CODES.FORMAT:
                    return formatCode(PROTEXT.FORMATS.CHAR_05)
                case PROTEXT.CODES.END_OF_FILE:
                    return formatCode(PROTEXT.FORMATS.CHAR_1A)
                default:
                    return [code]
            }
        }

        if let substitute = PROTEXT.SUBSTITUTES[base] {
            return Array(substitute.utf8)
        }

        // Try the character without its accents, eg. `ŵ` -> `w`
        let folded = String(base).folding(options: .diacriticInsensitive, locale: nil)
        if let ascii = folded.first?.asciiValue, folded.count == 1, ascii >= 0x20 && ascii < 0x7F {
            return [ascii]
        }

        return nil
    }


    /**
     Return a string's character, if it contains exactly one.
     */
    internal static func singleCharacter(_ string: String) -> Character? {

        return string.count == 1 ? string.first : nil
    }


    /**
     Return a Protext format code sequence.
     */
    private static func formatCode(_ code: UInt8) -> [UInt8] {

        return [PROTEXT.CODES.FORMAT, code]
    }
}
