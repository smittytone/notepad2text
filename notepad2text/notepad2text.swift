/*
    notepad2text
    notepad2text.swift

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


/**
    Main entry point
 */
@main
struct Notepad2Text {

    public static func main() async throws {

        // Make sure the signal does not terminate the application
        Stdio.enableCtrlHandler("notepad2text interrupted -- halting")

        var settings = Settings()
#if os(macOS)
        Stdio.settings.useEmoji = true
#endif

        // No arguments? Show Help
        if CommandLine.arguments.count == 1 {
            showHelp()
            Stdio.exitApp()
        }

        // Expand composite flags
        let collatedArguments = Cli.unify(args: CommandLine.arguments)

        // Process the (separated) arguments
        var files: [String] = []
        var argIsAValue = false
        var argCount = 0
        var previousArgument = ""
        for argument in collatedArguments {
            if argIsAValue {
                // Make sure we're not reading in an option rather than a value
                if argument.prefix(1) == "-" {
                    Stdio.reportErrorAndExit("Missing value for \(previousArgument)")
                }

                argIsAValue = false
            } else {
                switch argument {
                    case "-f", "--force":
                        settings.forceWrite = true
                    case "-m", "--markdown":
                        settings.returnMarkdown = true
                    case "-s", "--stop":
                        settings.haltOnFirstError = true
                    case "-r", "--reverse":
                        settings.reverseConversion = true
                    case "-c", "--compatiblename":
                        settings.fixName = true
                    case "-v", "--verbose":
                        settings.showInfo = true
                    case "--stdout":
                        settings.outputAsFile = false
                    case "-h", "-help", "--help":
                        showHelp()
                        Stdio.exitApp()
                    case "--version":
                        showHeader()
                        Stdio.exitApp()
                    default:
                        if argument.prefix(1) == "-" {
                            Stdio.reportErrorAndExit("Unknown argument: \(argument)")
                        } else {
                            files.append(argument)
                        }
                }

                previousArgument = argument
            }

            argCount += 1

            // Trap commands that come last and therefore have missing args
            if argCount == CommandLine.arguments.count && argIsAValue {
                Stdio.reportErrorAndExit("Missing value for \(argument)")
            }
        }

        // Pre-process the file list looking for directories.
        // We also take the time to rationalise the paths of passed files
        settings.files = processPaths(files, settings.reverseConversion)
        if settings.files.count == 0 {
            let errorMessage = settings.reverseConversion ? "No text files passed for conversion" : "No Protext files passed for conversion"
            Stdio.reportErrorAndExit(errorMessage)
        }

        // Check we have extant files
        settings.files = checkFiles(settings.files)
        if settings.files.count == 0 {
            let errorMessage = settings.reverseConversion ? "No text files located for conversion" : "No Protext files located for conversion"
            Stdio.reportErrorAndExit(errorMessage)
        }

        // Convert the file(s) to text/markdown
        processFiles(settings)

        // All done -- exit gracefully
        Stdio.exitApp()
    }


    /**
     Convert paths into absolutes, resolving passed directory paths
     as we go.

     - Parameters:
        - paths:   An array of paths as passed via the command line.
        - toPsion: Are we converting to .WRD not from it? Default: `false`.

     - Returns: An array of absolute paths to `WRD` files.
     */
    internal static func processPaths(_ paths: [String], _ toProtext: Bool = false) -> [String] {

        var validFiles: [String] = []
        for path in paths {
            let absolutePath = Path.getFullPath(path)
            if Path.doesPathReferenceDirectory(absolutePath) {
                // `absolutePath` references a directory so get the file list from it
                let directoryContentsEnumerator = FileManager.default.enumerator(atPath: absolutePath)
                while let file = directoryContentsEnumerator?.nextObject() as? String {
                    // NOTE This does not traverse sub-directories
                    let subPath = absolutePath + "/" + file
                    if checkExtention(subPath, toProtext) && !Path.doesPathReferenceDirectory(subPath) {
                        validFiles.append(subPath)
                    } else {
                        Stdio.reportWarning("\(path) is not of the correct type -- it will not be processed")
                    }
                }
            } else {
                // `absolutePath` references a file, so check its extension
                if checkExtention(absolutePath, toProtext) {
                    validFiles.append(absolutePath)
                } else {
                    Stdio.reportWarning("\(path) is not of the correct type -- it will not be processed")
                }
            }
        }

        return validFiles
    }


    /**
     Compare a supplied file's extension to those allowed as inputs.

     Protext files do not need to have file extensions (the use of .NPD is personal preference).
     The manual says they can by up to 12 characters (8.3, esssntially) and that's the only limit.
     So for conversion to text or Markdown, we allow both empty and `.NPD`.

     - Parameters:
        - path:      The full path to the target file.
        - toProtext: `true` if we're converting from Markdown/text, otherwise `false`.

     - Returns: `true` if the extension is good, otherwise `false`.
     */
    private static func checkExtention(_ path: String, _ toProtext: Bool) -> Bool {

        let supportedExtensions = toProtext ? ["TEXT", "TXT", "MD", "MARKDOWN", "MDOWN"] : ["", "NPD"]
        let extn = (path as NSString).pathExtension.uppercased()
        if supportedExtensions.contains(extn) {
            return true
        }

        return false
    }


    /**
     Check the existence of each file in a list of paths.

     - Parameters:
        - files: Array of paths to check.

     - Returns: An array of extant files. Empty on error.
     */
    private static func checkFiles(_ files: [String]) -> [String] {

        var validFiles: [String] = []
        var directory: ObjCBool = false
        for file in files {
            if FileManager.default.fileExists(atPath: file, isDirectory: &directory), !directory.boolValue {
                validFiles.append(file)
            } else {
                Stdio.reportError("File \(file) cannot be located -- it will be ignored")
            }
        }

        return validFiles
    }


    /**
     Process a sequence of Psion WRD or Text/Markdown files.

     - Parameters:
        - settings: The processing preferences.
     */
    private static func processFiles(_ settings: Settings) {

        for filepath in settings.files {
            switch Path.getFileData(filepath) {
                case .failure(let error):
                    if settings.haltOnFirstError {
                        Stdio.reportErrorAndExit(error.localizedDescription, Int32(error.code.rawValue))
                    } else {
                        Stdio.reportError(error.localizedDescription)
                    }
                case .success(let filedata):
                    if settings.reverseConversion {
                        // Convert text or Markdown to WRD
                        let result: DataResult = !filedata.isEmpty
                        ? NC100.convertText(filedata, settings)
                        : .failure(ProcessError(code: .fileEmpty))
                        outputProtext(result, settings, filepath)
                    } else {
                        // Convert Protext to text or Markdown
                        let result: StringResult = !filedata.isEmpty
                        ? NC100.convertProtext(filedata, settings)
                        : .failure(ProcessError(code: .fileEmpty))
                        outputText(result, settings, filepath)
                    }
            }
        }
    }


    /**
     Output the result of a Text/Markdown to NC100 Protext conversion.

     - Parameters:
        - result:         The result of the conversion operation.
        - settings:       Conversion preferences.
        - sourceFilePath: The path of the source file, for reporting.
     */
    private static func outputProtext(_ result: DataResult, _ settings: Settings, _ sourceFilePath: String) {

        switch result {
            case .failure(let error):
                let errorMessage = "File \(sourceFilePath) could not be converted: \(error.localizedDescription)"
                if settings.haltOnFirstError {
                    Stdio.reportErrorAndExit(errorMessage, Int32(error.code.rawValue))
                } else {
                    Stdio.reportWarning(errorMessage)
                }
            case .success(let fileData):
                // Output to a file: generate the name and extension
                let outFilePath = checkProtextFilename(sourceFilePath, settings.fixName)
                if FileManager.default.fileExists(atPath: outFilePath) && !settings.forceWrite {
                    fileExists(outFilePath, settings.haltOnFirstError)
                    return
                }

                let outFileURL = URL(fileURLWithPath: outFilePath)
                do {
                    try fileData.write(to: outFileURL)
                    Stdio.report("File \(sourceFilePath) converted to \(outFilePath)")
                } catch {
                    let errorMessage = "File \(outFilePath) could not be written"
                    if settings.haltOnFirstError {
                        Stdio.reportErrorAndExit(errorMessage)
                    } else {
                        Stdio.reportError(errorMessage)
                    }
                }
        }
    }


    /**
     Output the result of a Psion Word to Text/Markdown conversion.

     - Parameters:
        - result:         The result of the conversion operation.
        - settings:       Conversion preferences.
        - sourceFilePath: The path of the source file, for reporting.
     */
    private static func outputText(_ result: StringResult, _ settings: Settings, _ sourceFilePath: String) {

        switch result {
            case .failure(let error):
                let errorMessage = "File \(sourceFilePath) could not be converted: \(error.localizedDescription)"
                if settings.haltOnFirstError {
                    Stdio.reportErrorAndExit(errorMessage, Int32(error.code.rawValue))
                } else {
                    Stdio.reportWarning(errorMessage)
                }
            case .success(let processedText):
                if settings.outputAsFile {
                    // Output to a file: generate the name and extension...
                    var outFilePath = (sourceFilePath as NSString).deletingPathExtension
                    outFilePath += settings.returnMarkdown ? ".markdown" : ".text"
                    if FileManager.default.fileExists(atPath: outFilePath) && !settings.forceWrite {
                        fileExists(outFilePath, settings.haltOnFirstError)
                        return
                    }

                    do {
                        try processedText.write(toFile: outFilePath, atomically: true, encoding: .utf8)
                        Stdio.report("File \(sourceFilePath) converted to \(outFilePath)")
                    } catch {
                        Stdio.reportWarning("File \(outFilePath) could not be written: writing to stdout instead:")
                        Stdio.output(processedText)
                    }
                } else {
                    // Output to STDOUT, e.g. for piping
                    Stdio.output(processedText)
                }
        }
    }


    static private func fileExists(_ path: String, _ halt: Bool) {

        let errorMessage = "File \(path) already exists -- use `--force` to overwrite"
        let errCode: ProcessErrorKind = .fileAlreadyExists
        if halt {
            Stdio.reportErrorAndExit(errorMessage, Int32(errCode.rawValue))
        } else {
            Stdio.reportWarning(errorMessage)
        }

        return
    }

    /**
     Check a proposed output filename meets the NC100 Protext specification. Optionally, convert an
     incompatible name to one that is, i.e., up to eight ASCII letters (A-Z) or digits (0-9),
     with no initial digit. Accented letters are converted to their unaccented equivalents.
     A name with no allowed characters becomes `DOCUMENT`.

     - Parameters:
        - path: The output file's full path.
        - fixName: Convert the name if `true`, otherwise issue a warning.

     - Returns: A converted name suffixed `.NPD`. The filename will always be uppercase.
     */
    internal static func checkProtextFilename(_ path: String, _ fixName: Bool) -> String {

        var outFileURL = URL(fileURLWithPath: path).deletingPathExtension()
        let sourceName = outFileURL.lastPathComponent
        var name = outFileURL.lastPathComponent.uppercased()
        var change = ""

        // Protext filenames may only contain the ASCII letters A-Z and digits 0-9.
        // NOTE `CharacterSet.alphanumerics` and `.decimalDigits` are not used as they
        //      include non-ASCII letters and digits, eg. `É` and `١`
        let isAllowed: (Character) -> Bool = { $0.isASCII }

        if !name.allSatisfy(isAllowed) {
            if fixName {
                // Replace accented letters with their unaccented equivalents, eg. `É` becomes `E`,
                // then remove any remaining disallowed characters
                name = name.folding(options: .diacriticInsensitive, locale: nil).filter(isAllowed)
                change = "removing characters from name"
            } else {
                change = "rename before transferring to your device"
            }

            Stdio.reportWarning("The output filename (\(sourceName)) contains non-alphanumeric characters, which is not allowed by the NC100 -- \(change)")
        }

        if name.count > 8 {
            if fixName {
                name = String(name.prefix(8))
                change = "truncating name"
            } else {
                change = "truncate before transferring to your device"
            }

            Stdio.reportWarning("The output filename (\(sourceName)) is longer than the 8.3 format allowed by the NC100 -- \(change)")
        }

        // Fixing may have removed every character, eg. from `2024` or `---`
        if fixName && name.isEmpty {
            name = "DOCUMENT"
            Stdio.reportWarning("The output filename has no characters allowed by the NC100 -- using \(name).WRD")
        }

        outFileURL = outFileURL.deletingLastPathComponent()
        if #available(macOS 13, *) {
            return outFileURL.appending(component: "\(name).NPD", directoryHint: .notDirectory).path
        } else {
            return outFileURL.path + "/\(name).NPD"
        }
    }

}
