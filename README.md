# notepad2text 2.0.0

`notepade2text` 2.0.0 is a rewite in Swift and expansion of a 1990s program for converting [Amstrad NC100 Notepad](https://en.wikipedia.org/wiki/Amstrad_NC100) word processor files to Rich-text Format (RTF) written by Maksim Lin, then a student at Swinburne University in Melbourne, Australia. You can [find his original zip file here](https://www.ncus.org.uk/utils.htm#nc_to_rtf).

![Amstrad NC100 Notepad. Image (c) 2025, Tony Smith. All rights reserved](./images/img_0157.webp)

Maksim’s code was written in C and targeted Windows machines. I originally modified his code slightly to allow it to be built on a Unix machine: various Macs and Rspberry Pis. I have never tried to compile the updated code under any version of Windows because I’m not able to do so, but I am happy to consider pull requests that re-enable Windows usage if I have broken it. Please target the `develop` branch.

Being something of a code-formatting martinet, I took the opportunity to tidy up Maksim’s code. I have also added optional plain text output (handy if, like me, you’re pasting the result into web page or text editor) and enforced use of the Linux/macOS new line format: ie. `CRLF` to `LF`. It’s not hard to hack back if you’re a Windows user.

The C file is `np-rtf.c`. Maksim produced version 1.0; I wrote 1.1 and 1.2 which add plain text output and basic Markdown conversion.

In late 2026, I decided to add support for reverse conversions: Markdown or plain text (I don’t used RTF) to NC100. This quickly became a migration to Swift and my ‘standard’ CLI tool foundation code. Additionally, I wanted to support the NC100’s full character set of symbols and diactriticals in the ASCII 0-31 and 127-255 blocks. Additionally, I ran the new code through a more rigorous review process, which identified an number of major bugs and edge-case issues, and these have now been resolved.

![Amstrad NC100 Notepad available symbols and characters](./images/charset.webp)

This is version 2.0.0. It is distributed under the terms of the MIT Licence.
 
## Compilation

### Version 1.x

This is very straightforward:

```bash
cd /path/to/repo
gcc np-rtf.c -o notepad2text
```

You can now copy the build to any location in your `PATH`, e.g.:

```bash
sudo mv notepad2text /usr/local/bin
```

### Version 2.x

```bash
cd /path/to/repo
swift build -c release
sudo mv .build/releases/notepad2text /usr/local/bin
```

## Version 2.x Usage

Copy across a word file (eg. `file.npd`) from the NC100 then run:

```bash
notepad2text file.npd
```

The output will be in same directory but named `file.text`.

### Markdown

`notepad2text` can convert NC100 to Markdown: use the `--markdown` or `-m` flag:

```bash
notepad2text --markdown file.npd
```

The output will be in same directory but named `file.markdown`.

Markdown conversion is necessarily limited: Protext has only one headline size, and beyond bold and italic, no other Protext text styles have Markdown equivalents. I will be exploring other styling and layout options for Markdown conversion going forward.

Both types of output file use the Linux/macOS new line format.

The conversion system is straightforward:

| NC100 Format | Markdown |
| --- | --- |
| Enlarged | Level One Heading (`#`) |
| Bold | Bold (`**...**`) |
| Italic | Italic (`_..._`) |
| Bold + Italic | Bold + Italic (`_**...**_`) |

All other NC100 formatting codes are ignored and removed from the output. `_` is used for italic text to differentiate it when combined with bold. 

### Protext

You can convert a plain-text or Markdown file to the Protext format used by the NC100: include the `--reverse` (or `-r`) flag:

```bash
notepad2text story.md --reverse
```

This will generate the file `STORY.NPD`, which can then be transferred to the NC100.

Conversion from Markdown uses the coding as described above.

The NC100 has a 12-character limit on filenames, so you will need to correct this before transfer if your source file has a longer name. Or pass the `--compatiblename` (or `-c`) flag to have `notepad2text` do this for you.

### Overwriting Previous Output

By default, `notepad2text` will not overwrite an existing file. If you’re sure it’s safe to do so, include the `--force` flag to automatically overwrite the existing file.

### Output to STDOUT

To pipe the output from `notepad2text` into another command-line program, include the `--stdout` flag:

```bash
notepad2text --stdout ~/2000AD.NPD | grep Tharg
```

## Version Management

The source of truth for version information is the *Xcode* project. If you compile `notepad2text` for macOS using the Swift compiler, the file `swift.plist` will be compiled into the binary to provide version information and to permit subsequent notarisation (after code signing).

The `sync-version.sh` script is my tool to update the subsidiary files after I have updated the app using *Xcode*. The current version of the app, in the `main` branch of the repo, will always contain up-to-date `notepad2text` version information with the subsidiary version information files, so you should not need to alter these files yourself. The script is currently macOS only.

## Release Notes

See [Changelog](./CHANGELOG.md)

`notepad2text` 2.x is copyright © 2026, Tony Smith. Its source code is released under the MIT Licence.

_This software was written by a human. AI was used to research algorithms, for testing and for review. All code portions generated by AI have been reviewed and modified by a human._
