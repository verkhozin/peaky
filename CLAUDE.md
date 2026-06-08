# Project rules

## Code language: English only — strict

All code in this project MUST be written in English only. Zero Cyrillic / non-English characters anywhere in code or code-adjacent text.

This includes, without exception:
- Variable, function, class, type, module, and file names
- Inline comments and docstrings
- Log messages, error messages, exception text
- UI strings shown to the user
- Commit messages, branch names, PR titles/descriptions
- Test names and test descriptions
- Config keys/values, env var names
- README and other docs inside the repo

The user often writes prompts in Russian — this does NOT mean code should contain Russian. Chat language and code language are independent. Code is always English.

If user-facing UI strings need to be localized later, do it via a proper i18n layer (string keys + locale files), not by writing non-English literals inline.
