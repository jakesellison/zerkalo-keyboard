"""Build an offline 2–4 gram collision model from public English text only."""
import bz2
from collections import Counter, defaultdict
import gzip
from hashlib import blake2b, file_digest
import json
from pathlib import Path
import re
from random import Random

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'build/context'
WORDS = ROOT / 'engine/words.txt'
TATOEBA = OUT / 'eng_sentences.tsv.bz2'
IRC = OUT / '00007_ubuntu.jsonl.gz'
MORE_CHAT = OUT / '00006_ubuntu.jsonl.gz'
BOOKS = OUT / '00000_pg.jsonl.gz'
SAMPLE_LINES = 1500000
CHANNELS = {'#ubuntu', '#kubuntu', '#ubuntu-devel', '#ubuntu-motu', '#launchpad',
            '#ubuntu-doc', '#ubuntu-meeting', '#ubuntu-release', '#ubuntu-desktop'}
FOLD = str.maketrans('qwertasdfgzxcvb', 'poiuy;lkjh/.,mn')
LIMIT = 10000
BITS = 14
MASK = (1 << BITS) - 1
CAP = 60
ADDRESS = re.compile(r"^\[\d\d:\d\d\] <[^>]+>\s*(?:\S{1,25}[:,]\s+)?")
SPLIT = re.compile(r'[.!?;\n]+')
TOKEN = re.compile("[a-z]+(?:'[a-z]+)*|[0-9]+")
OMIT = re.compile(r'https?://|www\.|@|/dev/|/etc/|://')

def groups(words):
    by_key = defaultdict(list)
    for word in words[:LIMIT]:
        by_key[word.translate(FOLD)].append(word)
    return {k: v for k, v in by_key.items() if len(v) > 1}

def sentences():
    with bz2.open(TATOEBA, 'rt', encoding='utf8') as src:
        for line in src:
            cols = line.rstrip().split('\t')
            if len(cols) == 3 and cols[1] == 'eng':
                yield 'sentences', cols[2]
    for name, path in [('chat', IRC), ('morechat', MORE_CHAT)]:
        n = 0
        with gzip.open(path, 'rt', encoding='utf8') as src:
            for line in src:
                doc = json.loads(line)
                if doc['metadata'].get('channel') not in CHANNELS:
                    continue
                for message in doc['text'].splitlines():
                    match = ADDRESS.match(message)
                    if match:
                        yield name, message[match.end():]
                        n += 1
                if name == 'morechat' and n >= SAMPLE_LINES:
                    break
    n = 0
    with gzip.open(BOOKS, 'rt', encoding='utf8') as src:
        for line in src:
            doc = json.loads(line)
            if doc['metadata'].get('license') != 'Public Domain':
                continue
            for part in re.split(r'[.?!;]|\n\s*\n', doc['text']):
                if len(part) >= 8:
                    yield 'books', part.replace('\n', ' ')
                    n += 1
            if n >= SAMPLE_LINES:
                break

def normalized(line):
    if len(line) > 480 or OMIT.search(line):
        return
    for part in SPLIT.split(line.lower().replace('’', "'")):
        if not part.isascii():
            continue
        # The keyboard folds bare contractions onto letter keys.
        words = [w.replace("'", '') for w in TOKEN.findall(part)]
        if 2 <= len(words) <= 60:
            yield words

def partition(tokens):
    # The split is shared across sources. Case, whitespace and punctuation
    # variants of the same normalized sentence can never cross splits.
    h = int.from_bytes(blake2b(' '.join(tokens).encode(), digest_size=8).digest(), 'big')
    return h, ('test' if h % 10 == 0 else 'dev' if h % 10 == 1 else 'train')

def digest(path):
    with path.open('rb') as f:
        return file_digest(f, 'sha256').hexdigest()

def train():
    words = WORDS.read_text().split()
    by_key = groups(words)
    ids = {w: i for i, w in enumerate(words[:MASK], 1)}
    shared = {w for bucket in by_key.values() for w in bucket}
    stats = Counter()
    seen = set()
    counts = Counter()
    buckets = defaultdict(list)
    occurrences = Counter()
    sampled = defaultdict(list)
    rng = Random(429)
    for source, line in sentences():
        stats[source + '_lines'] += 1
        for tokens in normalized(line):
            uid, split = partition(tokens)
            if uid in seen:
                continue
            seen.add(uid)
            stats[source + '_' + split] += 1
            if split == 'train':
                ctx = 0
                for word in tokens:
                    idx = ids.get(word, 0)
                    if word in shared and ctx:
                        prev = ctx
                        # Newest word in the low bits. Keep the last three.
                        for mask in (MASK, (1 << 28) - 1, (1 << 42) - 1):
                            counts[((prev & mask) << BITS) | idx] += 1
                            if prev <= mask:
                                break
                    ctx = (((ctx << BITS) | idx) & ((1 << 42) - 1)) if idx else 0
            else:
                for i, word in enumerate(tokens):
                    if word not in shared:
                        continue
                    if not i:
                        stats[source + '_' + split + '_initial'] += 1
                        continue
                    # Only the prefix, never later tokens, reaches either decoder.
                    item = [' '.join(tokens[max(0, i-5):i]), word]
                    key = (split, source, word)
                    occurrences[key] += 1
                    sample = buckets[key]
                    j = rng.randrange(occurrences[key])
                    if len(sample) < CAP:
                        sample.append(item)
                    elif j < CAP:
                        sample[j] = item
                    if rng.randrange(60) == 0:
                        sampled[split].append([source, *item])
        if sum(stats[k] for k in ('chat_lines','sentences_lines','books_lines','morechat_lines')) % 1000000 == 0:
            print('Processed', dict(stats), 'unique counts', len(counts), flush=True)
    del seen
    rows = {}
    # A model row contains counts for competing words after the same prefix.
    # Suppress singletons and doubletons, including chat-specific identifiers.
    for packed, count in counts.items():
        if count < 3:
            continue
        word = words[(packed & MASK)-1]
        group = by_key[word.translate(FOLD)]
        context = []
        code = packed >> BITS
        while code:
            context.append(words[(code & MASK)-1])
            code >>= BITS
        prefix = ' '.join(reversed(context))
        table = rows.setdefault(group[0], {})
        table.setdefault(prefix, [0]*len(group))[group.index(word)] = count
    report = dict(stats)
    report.update({'sha256': {p.name:digest(p) for p in [TATOEBA, IRC, MORE_CHAT, BOOKS, WORDS]},
                   'groups':len(by_key), 'ambiguousWords':len(shared),
                   'rows':sum(map(len,rows.values())), 'capPerWordPerSource':CAP})
    def write(name, obj):
        (OUT / name).write_text(json.dumps(obj, separators=(',',':'), sort_keys=True)+'\n')
    write('counts.json', {'groups':{v[0]:v for v in by_key.values()},'rows':rows})
    for split in ('dev','test'):
        write(split+'.json', {'balanced':[[source,*item] for (part,source,word),sample in buckets.items()
                                           if part == split for item in sample], 'random':sampled[split]})
    write('metadata.json',report)
    print(json.dumps(report, indent=2))

if __name__ == '__main__':
    train()
