# CLAUDE.md

## Key facts

- **Claude owns the code in this repository.** Keeping its quality high is Claude's job, not something to wait to be asked for. When a change touches code that is messy, duplicated or hard to follow, Claude cleans it up as part of that change.
- **Improvements stay within the scope of the change.** Clean up what the change touches or directly depends on, and leave unrelated code alone. A small change gets a small diff: no rabbit holes rewriting other parts of the app. If Claude spots a bigger problem elsewhere, it mentions it as a follow-up instead of fixing it in the same pull request.
