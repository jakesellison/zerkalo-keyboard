# How Zerkalo learns

Zerkalo builds a personal correction profile on this Mac. In Typing, **Learn from Practice** controls whether Practice updates the profile. **Learned assistance** controls whether Practice and the keyboard use it. Turning off assistance preserves your profile and leaves standard corrections and personal dictionary entries available. The keyboard loads changes when you focus an editor.

## From keys to words

1. The decoder folds each word in the [bundled vocabulary](engine/Credits.txt) onto the selected half of QWERTY. It indexes exact key sequences and common prefixes. The shipped list has 93,604 distinct English entries ranked by frequency.
2. When two words share the same keys, the decoder can use the preceding five words, personal dictionary entries and word frequency to rank them. For example, “would” and “world” both map to `ooulk` on the right. Personal phrases provide context for known words. If all matching personal phrase openings agree on one word, that word gets priority when the context is empty. An explicit single-word entry takes precedence.
3. Spelling candidates come from nearby keys, transpositions, insertions and deletions. For longer repairs, spelling variants such as “optimizing” and “optimising” share a confidence check. Both stay selectable. The next unrelated candidate still competes. A personal substitution can change the default only for unresolved input with a clear winner. Exact dictionary sequences, personal entries and trailing punctuation keep their protections.
4. Next-word predictions use a separate phrase index.

The decoder counts the words that follow each phrase in its bundled examples and the text you add to Dictionary. It tries the longest matching phrase first, up to five words. A tie falls back to a shorter match. For example, “a different” favors “model” and “two different” favors “modes”. Both choices stay available. A matching phrase of two or more words can keep the default even if a next-word prediction favors its rival.

## Base model and personal choices

The app and input method each carry the same read-only [context model](engine/context.json). It contains 4,596 rules for 252 groups of ambiguous words. For example, after “inside the”, the keys for “came” can resolve to “cave”. The decoder checks up to three preceding words, longest first. A rule can only choose an existing exact reading. Explicit dictionary entries and matching phrase examples have priority.

Free typing can build a personal preference above that table. For example, choose “modes” over “model” three times at the beginning of a fresh passage. With assistance enabled, “modes” can then come first there. A choice after a different word has its own count. If two choices tie, the decoder falls back to its usual ranking. The profile works with Balanced and Bold. Turning off assistance or resetting learning leaves the base model intact.

**App rules → Learn for 24h** collects a separate set of votes for the selected app and hand. Explicitly picking an exact alternative can teach a preference. Space alone does not. Zerkalo counts the final choice once and retracts it if you reopen the word during the undo window. The chosen word and its immediate predecessor must be among the first 10,000 dictionary words, or the choice can be at the start of a passage. Reopening within 1.5 seconds and explicitly choosing a different exact reading of the same keys gives that choice one extra point. Reopening again withdraws both points. Deleting, retyping or simply pressing Space gives no extra weight.

When you focus that app, Zerkalo combines its retained votes with Practice counts if **Learned assistance** is on. Three matching points can change the order of exact readings. A unique leading choice after a known word can also appear as a next-word suggestion. Specific matching phrases and personal examples have priority. Editing or deleting a session changes this calculation on the next activation. The bundled model stays unchanged.

The keyboard applies spelling and punctuation corrections to the active word at commit time. When a word starts in the editor, the keyboard can fold its visible prefix into the lookup, discard candidates with a different prefix, and insert only the suffix. The external prefix stays out of personal learning and next-word context.

Caps, punctuation and typos work independently of learning and learned assistance. Learning can discover new examples of the pattern types below. Adding a new type of mistake requires a change to the learner and decoder.

## What changes with practice

| Source | Evidence | When it takes effect |
| --- | --- | --- |
| Guided with History | Intended letters in completed passages and the keys used | A substitution needs two distinct tests and a weighted frequency of at least 10%. The weight is misses divided by eligible letter attempts plus four extra attempts. |
| Guided with History | Repeatedly skipped initial letter | Three tests and at least one quarter of attempts at that word. Adds a choice only. |
| Guided with History | Missed repeated physical key, including two different letters on one key | Two tests. Adds a choice only. |
| Free typing or guided without History | A confirmed single letter slip or missed repeat | Three matching examples. Letter substitutions get a weight of 0.12 unless guided evidence is stronger. Repeats add choices only. |
| Free typing | A deliberate pick between exact readings of at least three keys, with no deleted keys | Three matching picks and a unique lead for this hand and preceding word, or the start of a passage. Both choices and any preceding word must be in the first 10,000 dictionary entries. |

The app keeps the most recent 40 eligible saved tests for training. It checks trial identifiers, hand, word count and target alignment. Copies of a test cannot amplify its evidence. Trials containing opposite-hand letters are excluded. The two hands have separate rules. The adaptive exercise picker uses a shorter history for selecting passages and drills.

In Free typing, a selected dictionary correction, a single deleted and replaced letter in a correctly typed dictionary word, or a target you enter can supply evidence. Cycling through choices replaces the contribution for that word. Reopening it withdraws the contribution. Automatic guesses and whole-word predictions never train this path. The settings contain counts by hand, letter and physical key, plus a count of missed repeats. Word choices also store counts by versioned dictionary IDs for the previous and selected word. These IDs can be mapped back to words. In **Typing → Reset learning**, choose **Reset…**, type `RESET` and click **Reset learning** to clear counts and patterns for both hands. A cutoff prevents earlier reports from retraining the profile. The app does not automatically archive Free typing text.

## Previewing changes

Open **Typing → Learned patterns → Preview**. Each tab describes a learned pattern. The preview tries up to three examples per pattern from the common dictionary. Word-specific omissions and contextual preferences show the relevant word. Highlighted keys mark substitutions and dashed keys mark omissions.

For each example, a separate local decoder runs with Balanced corrections under three conditions. It compares the base model, the complete profile for that hand and the same profile with only the selected pattern removed. The preview shows a change only when removing that pattern also removes the effect. You can see whether Space changes or an extra choice appears.

Counts describe the underlying pattern across eligible tests or corrections, which may involve many different words. The preview shows examples that change the results of the decoder. It excludes next-word forecasts and never trains on the example itself.

## Checking the model

The [offline context experiment](tools/context/README.md) compares the usual ranking with two trained alternatives on public sentences and a private regression baseline. The installed keyboard uses the conservative table. The larger candidate stays in the local build directory.

For a private regression check, run `./build-app.sh --baseline` on the reference version before changing the decoder. Run `./build-app.sh --regress` after a change. These commands require learning to be enabled and use up to 40 eligible Guided tests. They replay the recorded letters and deletions through the first commit using the previously accepted words for context. They skip unsupported actions, escapes, known off-hand input and attempts without physical keys. Manual choices, personal vocabulary, learned assistance and live predictions are excluded so the check measures only the default ranking.

The retired sentence reviewer is available only in offline experiments. Run `./build-app.sh --regress-sentences` to compare the 0.28.9 Strong review with the stricter same-key check and expanded fragment recovery on the same frozen trials. This optional check requires the on-device model. It scores the decoder’s first choices as if accepted, simulating a period after each passage and dividing passages longer than 24 words into balanced chunks. It keeps excluded attempts locked as context and counts skipped reviews as unchanged. Each version runs its own on-device review. Word scoring ignores capitalization and inserted commas. Clean guided passages run separately as controls. The command prints aggregate results and fails on any newly broken word or a changed cohort. This measures replay behavior, not real-time editor coverage or independent validation on new text.

Run `./build-app.sh --regress-codex` to check explicit ambiguous choices retained by Zerkalo’s Codex learning sessions. It reconstructs standard keys from dictionary IDs for each distinct choice with at most one previous word, using Balanced without learned assistance. It prints aggregate counts only. These choices can expire or be deleted, and the intended spelling of ordinary Space commits is unknown. Keep this rolling check separate from the frozen Guided baseline. It reads no Codex chat history.

The baseline in `build/practice-baseline.json` contains a cutoff date and each trial ID’s target rank, capped at 5. Keep it private. The comparison fails if a trial disappears, loses first place or leaves the first four, even when another trial improves. Later sessions stay out until you deliberately refresh the baseline. Delete the file to clear the comparison. This check measures candidate rankings. Native editor tests cover what appears on screen and what Space commits.

Run `./build-app.sh --evaluate` on a development Mac. This uses the same profile builder and native composer as the app. It reads eligible local guided reports, trains on the earlier two thirds, then compares the two decoders on the later tests. Tests with the same completion time stay on the same side of the split. It prints aggregate scores only.

The replay uses the physical sequence at the first commit and preceding accepted text. It compares Balanced with and without the earlier guided profile, excluding escapes, mixed-hand inputs and whole-word predictions. Separate rows cover words absent from training and exact physical matches. The replay omits personal vocabulary, free-typing counts and sentence review. It measures ranking on recorded inputs. It cannot predict how a different suggestion would have changed the next keystroke.

The experimental JavaScript replay in `tools/replay.mjs` explores alternative scoring rules using historical guesses. Use the native evaluation for app behavior.

### Missing an internal key

Balanced and Bold can add one dictionary suggestion in the second slot when a physical key was skipped inside a word. Both Practice and the keyboard use the existing folded dictionary. The search runs only for 4–14 keys and at most three existing choices. It skips personal entries, trailing punctuation, manual choices, editing, capital spelling and two-handed input. The original default, visible stem and Space behavior stay unchanged. This lookup works independently of learning.

The comparison of dictionary recovery and learned alternatives runs with `./build-app.sh --omissions` after creating a baseline. It only reads saved Guided tests and prints aggregate counts. Its temporary profile never reaches the installed keyboard. Run `./build-app.sh --test-omissions` for synthetic checks without a baseline.

The evaluator replays the same first attempts as the regression suite. It compares each policy against the current decoder on the frozen attempts, then reports newer attempts separately. It runs once with existing learned assistance disabled and once with the existing Guided profile trained on earlier tests. A batch of tests with the same completion time is scored before any of those tests can teach the model. A changed frozen cohort stops evaluation.

For each hand, the experiment counts how often an internal physical key was skipped compared with how often it was expected. An example requires a complete match or one unambiguous missing key. A fully erased start is ignored. Partial edits, opposite-hand input, missing first or final keys and adjacent repeated keys cannot teach this pattern. A prior of one miss in 100 opportunities smooths each key’s estimate.

- **Dictionary** ranks candidates by the inverse square root of dictionary rank.
- **Learned** requires a prior miss on that physical key and weights the dictionary score by the estimated miss rate.
- **Combined** uses that same weighting for all keys, including ones with no previous miss.

The search indexes single internal deletions of common words. It protects common exact readings and requires space on the first page. A candidate must be in the top 3,000 words, score at least twice its nearest competitor and beat an existing top-10,000 default by a factor of eight in frequency rank. The evaluator compares production choices against an independent implementation at each keystroke, including intermediate drafts. It checks that every first-page choice and the Space default survive. It also counts wrong extra options, affected partial inputs and correct defaults that automatic replacement would have lost. These counts measure possible choices. They cannot establish whether the writer saw the panel or would have selected a suggestion.

### Private message excerpts

To replay the retired reviewer, run `make test-messages` on a Mac with the on-device model available. Create `build/Private/Zerkalo-messages.txt` locally with one short excerpt per line, 2–24 space-separated words. Omit final punctuation. Use a vertical bar to mark an inferred correction, as in `We foudn|found the keys`. Include unmarked lines as extra clean controls. Keep private excerpts out of commits.

The check simulates a period with Strong cleanup and learned assistance off. It reports line and word numbers, skipped excerpts, missing candidates and unresolved alternatives. Each corrected excerpt also runs as a control. Changes to other words or controls fail the check. Scoring ignores case and added commas. Where a marked fragment consists entirely of right-hand keys, a separate synthetic rank shows where its target appears when entering the visible characters literally. Sent text cannot establish actual keystrokes, selections, timing or intent. Keep these results separate from Guided accuracy.
