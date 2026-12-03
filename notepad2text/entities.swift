/*
    notepad2text
    entities.swift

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


public typealias StringResult = Result<String, ProcessError>
public typealias DataResult = Result<Data, ProcessError>


/*
    Configuration data for Word file processing operations.
*/
public struct Settings {

    public var showInfo: Bool               = false                 // Logging on or off
    public var haltOnFirstError: Bool       = false                 // RESERVED FOR FUTURE USE
    public var forceWrite: Bool             = false                 // Overwrite existing files
    public var returnMarkdown: Bool         = false                 // If `true`, create Markdown from Word 3, not plain text
    public var reverseConversion: Bool      = false                 // Convert to Protext
    public var outputAsFile: Bool           = true                  // Set to false with `--stdout`
    public var fixName: Bool                = false                 // Make output filename to Protext safe
    public var files: [String]              = []                    // List of paths of files to process


    public init() {

    }
}


/*
    Word file processing error codes.
    NOTE We require raw values for these, for output as stderr codes.
*/
public enum ProcessErrorKind: Int, Error {

    case noError                                        = 0
    // General file handling errors
    case fileAlreadyExists                              = 10
    case fileNotUTF8                                    = 11
    case fileEmpty                                      = 12
}


/*
    Structure to hold the outcome of a failed file processing operation.
    Supports `error.localizedDescription`.

    The `code` value will be an error code (ProcessErrorKind). Its raw value can be used as an exit code.

    The `text` property will be an error message. It is required only by certain errors,
    specifically those which interpolate information into the error message.
*/
public struct ProcessError: Error, LocalizedError {

    public var code: ProcessErrorKind                  = .noError
    public var text: String?                           = nil
    public var errorDescription: String? {
        switch self.code {
            case .noError:
                return nil
            // General File Errors
            case .fileEmpty:
                return "File not found"
            case .fileNotUTF8:
                return "Source file is not UTF-8"
            case .fileAlreadyExists:
                return "Output file already exists -- use `--force to overwrite"
        }
    }
}


/**
 A fragment of a line of Markdown: either literal text or a run of `*` or `_` emphasis delimiters.
 */
public struct InlineToken {

    var text: String = ""
    var delimiter: Character? = nil
    var count: Int = 0              // Delimiters remaining unmatched
    var originalCount: Int = 0
    var canOpen: Bool = false
    var canClose: Bool = false
    var openCodes: [UInt8] = []     // Protext formats opened by this run, outermost first
    var closeCodes: [UInt8] = []    // Protext formats closed by this run, innermost first
}


/**
 Record the state of a Markdown list at a given level of nesting.
 */
public struct ListLevel {

    var indent: Int                 // Column of the list marker in the source
    var contentIndent: Int          // Column of the list item's text in the source
    var ordered: Bool
    var delimiter: Character        // `.` or `)` for ordered lists, the bullet otherwise
    var number: Int                 // The current item's number (ordered lists only)

    var markerWidth: Int {
        return ordered ? "\(number)\(delimiter) ".count : 2
    }
}


/**
 A Markdown list item, as parsed from a single source line.
 */
public struct ListItem {

    var indent: Int
    var contentIndent: Int
    var ordered: Bool
    var delimiter: Character
    var number: Int
    var content: String
}


/**
 Track Markdown emphasis so that its markers are correctly nested.

 Protext formats may overlap, eg. `{I}{B}text{I}{B}`, but Markdown requires markers to be
 closed in the reverse order to that in which they were opened. So rather than write markers
 as format codes are read, record which markers are wanted and update the output only when
 text is about to be written. A marker that must close while markers opened after it are still
 wanted causes those markers to be closed first and then reopened.

 This also means that format codes which cancel out before any text is written produce no
 markers, that markers are only opened before non-whitespace text, and that closing markers
 are placed before any trailing whitespace, all of which Markdown requires.
 */
public struct MarkdownEmphasis {

    static let BOLD                     = "**"
    static let ITALIC                   = "_"

    private var wanted: [String]        = []        // Markers to apply to subsequent text, in the order requested
    private var open: [String]          = []        // Markers written to the output and not yet closed, outermost first


    /**
     Record whether a marker should apply to subsequent text.
     */
    mutating func set(_ marker: String, _ isWanted: Bool) {

        if isWanted {
            if !wanted.contains(marker) {
                wanted.append(marker)
            }
        } else {
            wanted.removeAll { $0 == marker }
        }
    }


    /**
     Close any open markers that are no longer wanted, plus any opened after them.
     */
    mutating func closeUnwanted(_ text: inout String) {

        let keep = open.prefix(while: { wanted.contains($0) }).count
        close(&text, keep)
    }


    /**
     Close all open markers, eg. at the end of a paragraph. Wanted markers will be
     reopened when more text is written.
     */
    mutating func closeAll(_ text: inout String) {

        close(&text, 0)
    }


    /**
     Open any wanted markers that are not already open.
     */
    mutating func openWanted(_ text: inout String) {

        for marker in wanted where !open.contains(marker) {
            text += marker
            open.append(marker)
        }
    }


    /**
     Close open markers, innermost first, leaving the outermost `keep` markers open.
     Closing markers are inserted before any trailing whitespace.
     */
    private mutating func close(_ text: inout String, _ keep: Int) {

        guard keep < open.count else { return }

        let trailingCount = text.reversed().prefix(while: { $0 == " " || $0 == "\t" }).count
        let trailing = String(text.suffix(trailingCount))
        text.removeLast(trailingCount)

        for marker in open[keep...].reversed() {
            text += marker
        }

        open.removeLast(open.count - keep)
        text += trailing
    }
}
