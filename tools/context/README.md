# Offline context model

The keyboard can represent several words with the same keys. The app and keyboard ship the conservative [context.json](../../engine/context.json) table. It uses one to three previous words to choose among existing exact matches. The [training manifest](training-v2.json) records source hashes and counts. Both the table and manifest come from public data. Private practice reports stay outside Git.

To verify a rebuild, compare `build/context/conservative.json` with `engine/context.json` using `cmp`. Changes to vocabulary ordering also require a new namespace for word-choice IDs in `engine.js` or a migration from the existing IDs.

## Data

- English text from [Tatoeba contributors](https://tatoeba.org/en/downloads), [CC BY 2.0 FR](https://creativecommons.org/licenses/by/2.0/fr/). The English export changes over time. The training script normalizes and aggregates the text.
- [Ubuntu IRC, Common Pile v0](https://huggingface.co/datasets/common-pile/ubuntu_irc), shard 00007 and the first 1.5 million matching messages of 00006 through the last complete document. The dataset card describes the logs as public domain. See Kandpal et al., [The Common Pile v0.1](https://arxiv.org/abs/2506.05209). The sample uses nine predominantly English technical discussion channels.
- [Project Gutenberg, Common Pile](https://huggingface.co/datasets/common-pile/project_gutenberg), shard 00000. Use documents labeled Public Domain, stopping after the book containing the 1.5 millionth eligible fragment.
- [Zerkalo vocabulary](../../engine/Credits.txt), derived from wordfreq. The first 10,000 entries define the candidate groups. Both members of a pair must be in this subset. More obscure dictionary rivals remain available to the baseline and the experiment.

Use Python 3.11+ and Node 22+. From the repository root, download the public archives into the ignored build folder. Neither the builder nor public evaluator reads Practice.

```sh
mkdir -p build/context
curl -fL https://downloads.tatoeba.org/exports/per_language/eng/eng_sentences.tsv.bz2 -o build/context/eng_sentences.tsv.bz2
curl -fL https://huggingface.co/datasets/common-pile/ubuntu_irc/resolve/main/v0/documents/00007_ubuntu.jsonl.gz -o build/context/00007_ubuntu.jsonl.gz
curl -fL https://huggingface.co/datasets/common-pile/ubuntu_irc/resolve/main/v0/documents/00006_ubuntu.jsonl.gz -o build/context/00006_ubuntu.jsonl.gz
curl -fL https://huggingface.co/datasets/common-pile/project_gutenberg/resolve/main/v0/documents/00000_pg.jsonl.gz -o build/context/00000_pg.jsonl.gz
python3 tools/context/train.py
node tools/context/benchmark.mjs tune
node tools/context/benchmark.mjs test
node tools/context/benchmark.mjs release
node tools/context/coverage.mjs
```

Input hashes and row counts are in `build/context/metadata.json`. Keep that folder private. It contains the downloads and short test contexts. The compact JSON models contain vocabulary and context rules. They do not include the downloaded archives, user identifiers or report files.

## What the scores mean

The builder strips chat headers, splits sentences, removes apostrophes and normalizes case. “Let's” and “lets” count as the same bare keys. Duplicate normalized sentences share one digest across all sources. Each digest selects one partition, approximately 80% training, 10% development and 10% test. This separates whole sentences. Related sentences, speakers and recurring phrases can still span partitions.

Count an ambiguous word following each known prefix up to length three. Drop counts below three. The shorter context supplies pseudocounts when a longer observation is scarce. With no evidence, keep the vocabulary default. Store just the decisions that differ from a shorter context, including reversals to the original default. The trial only reorders existing exact readings during one-handed typing. It defers to explicit dictionary words and the existing phrase rules.

Eight settings vary the strength of the shorter-context prior and how much the leading word must beat the fallback. The full model maximizes first-place hits on the development event sample. The conservative model minimizes losses there, breaking ties by gains. Both are evaluated on the same examples. Neither uses private scores for fitting. After reviewing these results, use a fresh independent split to estimate the benefit of future tuning.

- **Random sample** takes one in sixty eligible occurrences in expectation. It reflects these sources' use of ambiguous words.
- **Word comparison** limits each target to 60 examples per source. This stresses infrequent readings. Macro accuracy gives each represented word equal weight. The random and capped samples can overlap.
- **Coverage** runs separate hand-written checks for absent targets. They never enter the measured scores.

Both public benchmarks require a preceding word and send the correct folded keys and up to five preceding words to the bundled JavaScript decoder with one-handed typing active. They score the default on the final key. They exclude typing errors, live next-word guesses, learned profiles and personal dictionary entries. They measure disambiguation, not the proportion of all keystrokes typed correctly.

The release uses the original conservative settings (strength 24, ratio 2) with the expanded corpus. On 33,373 randomly sampled ambiguous examples, the right-hand decoder went from 31,945 to 32,050 correct first choices compared with v1. This comparison includes some previously evaluated sentences. On the fresh book and chat subsets alone, it gained 73 correct choices and lost four in 12,311 examples. These are decoder results on correctly keyed ambiguous words. They do not estimate overall typing accuracy.

## Optional private comparison

On a development Mac with a [frozen baseline](../../MODEL.md#checking-the-model), run these independently. Reuse the same baseline for every comparison. Do not recreate it between runs.

```sh
./build-app.sh --regress
./build-app.sh --regress --context
./build-app.sh --regress --conservative
```

The first command uses the bundled model. The two flags override it with the full and conservative builds in the local build folder, respectively. These commands replay eligible Guided attempts including mistakes and edits through the native composer. A single newly lost first choice or top-four result fails the gate, even if the total improves. Review the gains and losses separately. No command installs the trial in an editor.
