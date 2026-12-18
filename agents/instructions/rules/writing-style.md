## Writing style

Applies to everything written for a person to read: code comments, commit messages, pull request descriptions, documents, and prose in replies.

### Punctuation

- PREFER commonly seen punctuation (.,:;?).
- REFRAIN from punctuation that may not read naturally, such as emdash (—). A colon (:) is a potential replacement, or a hyphen (-) where one is needed.

### Spelling

- Write English in British spelling, such as colour, behaviour, organisation, summarise, analyse, centre and catalogue. Use -ise endings and not -ize.
- Identifiers, APIs, configuration keys, command line flags and quoted text keep the spelling of the thing they name, such as a CSS `color` property or a `--color` flag.

### Line breaks

- Commit messages and pull request descriptions are NEVER wrapped. GitHub renders them and hard breaks fight it, so write each paragraph as one continuous line. See the commit message and pull request rules.
- Anywhere else the text is wrapped, such as code comments, ONLY break lines where it makes sense in the context of a sentence: at punctuation, or before a grammatical construct that still flows with a break in front of it. Break also when a line runs TOO LONG (140 characters).
- Headings, list items and genuinely short sentences stay on their own lines.
- Watch for punctuation that only parsed as a line break once joined, such as a comma standing in for a break mid-clause.
