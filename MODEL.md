# How Zerkalo learns

Zerkalo builds a personal correction profile on this Mac. In Dictionary, **Learn corrections** controls whether Practice updates the profile. **Learned assistance** controls whether Practice and the keyboard use it. Turning off assistance preserves your profile and leaves standard corrections and personal dictionary entries available. The keyboard loads changes when you focus an editor.

## From keys to words

1. The decoder folds each word in the [bundled vocabulary](engine/Credits.txt) onto the selected half of QWERTY. It indexes exact key sequences and common prefixes. The shipped list has 93,604 distinct English entries ranked by frequency.
2. When two words share the same keys, the decoder can use the preceding five words, personal dictionary entries and word frequency to rank them. For example, “would” and “world” both map to `ooulk` on the right. Personal phrases provide context for known words. If all matching personal phrase openings agree on one word, that word gets priority when the context is empty. An explicit single-word entry takes precedence.
3. Spelling candidates come from nearby keys, transpositions, insertions and deletions. For longer repairs, spelling variants such as “optimizing” and “optimising” share a confidence check. Both stay selectable. The next unrelated candidate still competes. A personal substitution can change the default only for unresolved input with a clear winner. Exact dictionary sequences, personal entries and trailing punctuation keep their protections.
4. Next-word predictions use a separate phrase index. With Phrases + AI, Apple’s on-device model can supply additional possibilities after two words. Zerkalo does not fine-tune Apple’s model. Late responses cannot replace a choice you already made.

## What changes with practice

| Source | Evidence | When it takes effect |
| --- | --- | --- |
| Guided with History | Intended letters in completed passages and the keys used | A substitution needs two distinct tests and a weighted frequency of at least 10%. The weight is misses divided by eligible letter attempts plus four extra attempts. |
| Guided with History | Repeatedly skipped initial letter | Three tests and at least one quarter of attempts at that word. Adds a choice only. |
| Guided with History | Missed repeated physical key, including two different letters on one key | Two tests. Adds a choice only. |
| Free typing or guided without History | A confirmed single letter slip or missed repeat | Three matching examples. Letter substitutions get a weight of 0.12 unless guided evidence is stronger. Repeats add choices only. |

The app keeps the most recent 40 eligible saved tests for training. It checks trial identifiers, hand, word count and target alignment. Copies of a test cannot amplify its evidence. Trials containing opposite-hand letters are excluded. The two hands have separate rules. The adaptive exercise picker uses a shorter history for selecting passages and drills.

In Free typing, a selected dictionary correction, a single deleted and replaced letter in a correctly typed dictionary word, or a target you enter can supply evidence. Cycling through choices replaces the contribution for that word. Reopening it withdraws the contribution. Automatic guesses and whole-word predictions never train this path. The settings contain counts by hand, letter and physical key, plus a count of missed repeats. These counts last until **Forget all**. The app does not automatically archive Free typing text.

## Checking the model

Run `./build-app.sh --evaluate` on a development Mac. This uses the same profile builder and native composer as the app. It reads eligible local guided reports, trains on the earlier two thirds, then compares the two decoders on the later tests. Tests with the same completion time stay on the same side of the split. It prints aggregate scores only.

The replay uses the physical sequence at the first commit and preceding accepted text. It compares Balanced with and without the earlier guided profile, excluding escapes, mixed-hand inputs and whole-word predictions. Separate rows cover words absent from training and exact physical matches. The replay omits personal vocabulary, free-typing counts and asynchronous next-word predictions. It measures ranking on recorded inputs. It cannot predict how a different suggestion would have changed the next keystroke.

The experimental JavaScript replay in `tools/replay.mjs` explores alternative scoring rules using historical guesses. Use the native evaluation for app behavior.
