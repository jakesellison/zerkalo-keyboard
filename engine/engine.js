'use strict';
function makeDecoder(words, leftHand = false, contextModel = null) {
  const right = '67890yuiophjkl;nm,./',
    left = '54321trewqgfdsabvcxz';
  const active = leftHand ? left : right,
    opposite = leftHand ? right : left;
  const fold = Object.fromEntries(Array.from(opposite, (c, i) => [c, active[i]]));
  const keyPattern = leftHand ? /^[qwertasdfgzxcvb]+$/ : /^[yuiophjklnm;,./]+$/;
  const tokenPattern = leftHand
    ? /(?:^|\s)([qwertasdfgzxcvb]+)([!?]*)([ \t\n]*)$/i
    : /(?:^|\s)([yuiophjklnm;,./]+)([!?]*)([ \t\n]*)$/i;
  const signature = (w) => Array.from(w, (c) => fold[c] || c).join('');
  const index = new Map(),
    frequency = new Map();
  for (const word of words.split(' ')) {
    frequency.set(word, frequency.size + 1);
    const s = signature(word);
    if (!index.has(s)) index.set(s, []);
    index.get(s).push(word);
  }
  const starter = [
    'can you take a look at this',
    'can you look at this for me',
    'let me know what you think',
    'I will get back to you',
    'I think we should try it',
    'thank you so much',
    'thanks for your help',
    'how are you doing',
    'hello there',
    'hello world',
    'see you later',
    'this is a test',
    'I would like to try',
    'could you please send me the',
    'I was wondering if you could',
    'it would be great if we',
    'I am on my way',
    'I want to make a better version',
    'I will be there soon',
    'what do you think about this',
    'I just wanted to check in',
    'I need to get back to',
    'do you have time to chat',
  ];
  const learned = new Map();
  const openings = new Map();
  const patterns = [
    'each word',
    'every word',
    'next word',
    'first word',
    'one word',
    'last word',
    'the word',
    'at work',
    'to work',
    'hard work',
    'to send',
    'can just',
    'you just',
    'we just',
    'just want',
    'need to',
    'like to',
    'go to',
    'back to',
    'how to',
    'have to',
    'to go',
    'try to',
    'is good',
    'looks good',
    'very good',
    'good idea',
    'a box',
    'I like',
    'can do',
    'love you',
    'I have',
    'I see',
    'you are',
    'he is',
    'it was',
    'can make',
    'we should',
    'a lot',
    'your name',
    'and I',
    'I know',
    'I do',
    'I was',
    'hello world',
    'the world',
    'around the world',
    'I would',
    'you would',
    'we would',
    'she would',
    'they would',
    'he would',
    'I love',
    'we love',
    'you love',
    'would love',
    'need some',
    'want some',
    'have some',
    'some time',
    'please send',
    'a link',
    'the link',
    'this link',
    'I will',
    'you will',
    'we will',
    'as well',
    'very well',
    'good morning',
    'I just',
    'can I',
    'can we',
    'to make',
    'I made',
    'you made',
    'he made',
    'I think',
    'thank you',
    'I am',
    'this is',
    'here is',
    'it is',
    'is a',
    'is the',
    'a test',
    'for the',
    'in the',
    'on the',
    'going to',
    'want to',
    'I want',
    'let me',
    'can you',
    'to see',
    'do you',
    'see you',
    'I need',
    'my name',
    'is my',
    'a good',
    'a little',
    'at home',
    'we can',
    'I can',
    'one hand',
    'a better',
    'a friend',
    'the quick brown fox jumps over the lazy dog',
  ];
  const rank = (w) => frequency.get(w.toLowerCase()) ?? Infinity;
  function learn(text) {
    learned.clear();
    openings.clear();
    personalCompletions.clear();
    for (const line of text.split('\n')) {
      const explicit = /^[A-Za-z]+$/.test(line.trim());
      const tokens = line.match(/[A-Za-z]+/g) || [];
      if (tokens.length > 1) {
        const first = tokens[0].toLowerCase();
        const key = signature(first);
        if (!openings.has(key)) openings.set(key, new Set());
        openings.get(key).add(first);
      }
      for (const token of tokens) {
        // Known words in examples supply context, never a global override.
        if (!explicit && frequency.has(token.toLowerCase()) && !/[A-Z].*[A-Z]/.test(token)) continue;
        const key = signature(token.toLowerCase());
        let bucket = learned.get(key) || [];
        const form = explicit || /[A-Z].*[A-Z]/.test(token) ? token : token.toLowerCase();
        const existing = bucket.find((x) => x.word === form);
        if (!existing) bucket.push({ word: form, explicit });
        else if (explicit) existing.explicit = true;
        if (explicit) bucket.sort((a, b) => Number(b.explicit) - Number(a.explicit));
        learned.set(key, bucket);
        addCompletion(personalCompletions, key, form);
      }
    }
  }
  // Count each suffix separately so "my word" cannot inflate "check my word".
  // Restrict these extra examples to the last choice and 2+ words of context.
  const examples = [
    'a different model', 'try another model', 'the same model', 'a working model',
    'two different modes', 'three different modes', 'switch between modes', 'different typing modes',
    'check my work', 'finish the work', 'get to work', 'back to work',
    'take my word', 'the next word', 'the right word', 'type a word',
    'how it works', 'see what works', 'the first words', 'a few words',
    'a few sets', 'do two sets', 'the sun sets', 'it also lets', 'the app lets',
    'around the world', 'in the world', 'if you would', 'i think i would',
  ];
  const phrases = new Map(),
    nextPhrases = new Map();
  function countPhrase(before, word, personal, minimum = 1) {
    for (let n = minimum; n <= Math.min(5, before.length); n++) {
      const key = before.slice(-n).join(' ');
      if (!phrases.has(key)) phrases.set(key, new Map());
      const counts = phrases.get(key);
      const entry = counts.get(word) || { personal: 0, common: 0 };
      if (personal) entry.personal++;
      else entry.common++;
      counts.set(word, entry);
    }
  }
  function indexPhrases(text = '') {
    phrases.clear();
    nextPhrases.clear();
    for (const example of examples) {
      const words = example.split(' ');
      countPhrase(words.slice(0, -1), words.at(-1), false, 2);
    }
    for (const [lines, personal] of [
      [text.split('\n'), true],
      [starter, false],
      [patterns, false],
    ]) {
      for (const line of lines) {
        const tokens = line.trim().split(/\s+/);
        const lower = tokens.map((t) => t.toLowerCase());
        const clean = lower.map((t) => t.replace(/[.,!?]+$/, ''));
        for (let i = 1; i < tokens.length; i++) {
          countPhrase(clean.slice(Math.max(0, i - 5), i), clean[i], personal);
          const key = lower[i - 1];
          if (!nextPhrases.has(key)) nextPhrases.set(key, []);
          nextPhrases
            .get(key)
            .push({
              before: lower.slice(Math.max(0, i - 8), i),
              after: tokens.slice(i, i + 4).join(' '),
              personal,
            });
        }
      }
    }
  }
  indexPhrases();
  function overlap(a, b) {
    let n = 0;
    while (n < a.length && n < b.length && a.at(-1 - n) === b.at(-1 - n)) n++;
    return n;
  }
  function inContext(prefix, options, minimum = 1) {
    const prev = prefix.toLowerCase().trim().split(/\s+/).slice(-5);
    if (!prev.at(-1)) return '';
    // Back off only when the longer context has no winner. Personal
    // examples take priority at equal length. Ties never depend on file order.
    for (let n = prev.length; n >= minimum; n--) {
      const counts = phrases.get(prev.slice(-n).join(' '));
      if (!counts) continue;
      let best = '', score = 0;
      for (const option of options) {
        const word = option.toLowerCase(), entry = counts.get(word);
        if (!entry) continue;
        const strength = entry.personal ? 1 + entry.personal : entry.common / (entry.common + 1);
        if (strength > score) {
          best = word;
          score = strength;
        } else if (strength === score && best !== word) best = '';
      }
      if (best) return best;
    }
    return '';
  }
  // Bundled offline phrase counts. The most common reading identifies the
  // same collision on either hand. Never introduce a new candidate.
  function collisionChoice(prefix, dict) {
    if (!contextModel || dict.length < 2) return '';
    const rules = contextModel[dict[0]];
    if (!rules || !prefix) return '';
    const prior = prefix.trim().toLowerCase().split(/\s+/).slice(-3);
    for (let n = prior.length; n; n--) {
      const word = rules[prior.slice(-n).join(' ')];
      if (word && dict.includes(word)) return word;
    }
    return '';
  }
  // Version 1 IDs refer to words.txt. Bump the namespace if its order changes.
  // Zero is a word at the start of a fresh context, never an unknown word.
  let readingVotes = new Map();
  const common = [...frequency.keys()].slice(0, 10000);
  const learnedNext = new Map();
  function readingID(prefix, word) {
    const prior = prefix.trim().toLowerCase().split(/\s+/).at(-1);
    const previous = prior ? rank(prior) : 0;
    return previous <= 10000 && rank(word) <= 10000 ? 'v1.' + previous + '.' + rank(word) : '';
  }
  function voteID(prefix, raw, word) {
    const dict = index.get(raw) || [];
    if (raw.length < 3 || !dict.includes(word) || rank(dict[1] || '') > 10000) return '';
    return readingID(prefix, word);
  }
  function preferredReading(prefix, dict) {
    if (!readingVotes.size || dict.length < 2) return '';
    let best = '', highest = 2;
    for (const word of dict) {
      const votes = readingVotes.get(readingID(prefix, word)) || 0;
      if (votes > highest) {
        best = word;
        highest = votes;
      } else if (votes === highest) best = '';
    }
    return best;
  }
  // The caller supplies the text before the cursor and the live keystrokes.
  function context(before, keys, normal, oneHand) {
    const text = before + keys;
    const match = text.match(tokenPattern);
    if (!match) return null;
    let raw = match[1],
      tail = match[2] + match[3];
    const prefix = text.slice(0, text.length - tail.length - raw.length);
    if (raw.length > 64) return null;
    const likely = oneHand && !normal && prefix === before;
    // A period, slash, comma or semicolon can be a letter or punctuation.
    while (raw.length > 1 && /[.,;/]$/.test(raw)) {
      const shorter = raw.slice(0, -1),
        key = raw.toLowerCase(),
        short = shorter.toLowerCase();
      const fullWord = index.get(key)?.[0],
        shortWord = index.get(short)?.[0];
      if (
        learned.has(key) ||
        (likely && fullWord && rank(fullWord) < 5000 && rank(short) > 12) ||
        (fullWord &&
          (inContext(prefix, index.get(key)) ||
            ((likely || rank(short) > 8000) && rank(fullWord) < rank(shortWord || '') * (likely ? 12 : 4))))
      )
        break;
      if (!shortWord && !learned.has(short) && fullWord) break;
      tail = raw.slice(-1) + tail;
      raw = shorter;
    }
    const key = raw.toLowerCase(),
      mine = learned.get(key) || [],
      dict = index.get(key) || [];
    const list = [...mine.map((m) => m.word), ...dict];
    const starters = !normal && !prefix.trim() && openings.get(key);
    const contextual = (starters && starters.size === 1 ? [...starters][0] : inContext(prefix, list)) ||
      (!normal && !tail && !mine.length && (likely || !prefix.trim()) &&
        (preferredReading(prefix, dict) || (likely && collisionChoice(prefix, dict))));
    const saved = mine.find((m) => m.explicit)?.word;
    const plain =
      rank(key) < 4000 ||
      [
        'lily',
        'jill',
        'jon',
        'jim',
        'kim',
        'milo',
        'john',
        'july',
        'hi',
        'ok',
        'yo',
        'lol',
        'omg',
        'hmm',
        'huh',
      ].includes(key);
    const preserve =
      (plain && !likely && !contextual) ||
      (raw.length > 1 && /[A-Z]/.test(raw.slice(1))) ||
      (key.length === 1 && key !== (leftHand ? 'e' : ';'));
    const first =
      saved || ((!preserve || likely) && list.find((w) => w.toLowerCase() === contextual)) || list[0];
    const format = (w) =>
      w === saved ? w : /^[A-Z]/.test(raw) ? w[0].toUpperCase() + w.slice(1) : w === 'i' ? 'I' : w;
    const options = [...new Set([first, ...list].filter(Boolean).map(format))].filter((w) => w !== raw);
    let accept = first ? format(first) : raw;
    const unambiguous = key.length >= 8 && /[;,./]/.test(key) && dict.length === 1;
    if (
      !saved &&
      (preserve || (!likely && !unambiguous && rank(accept) > 30000 && !mine.length && !contextual))
    )
      accept = raw;
    if (first && first.toLowerCase() === key && !saved) accept = raw;
    const protectedWord = normal && !strongSignal(key);
    if (protectedWord && !saved) accept = raw;
    return {
      protected: protectedWord,
      prefix,
      raw,
      tail,
      options: [...options, raw],
      accept,
      known: list.length > 0,
    };
  }
  // Cache short lists by mirrored prefix. No dictionary scan on the event path.
  const completions = new Map(),
    personalCompletions = new Map();
  function addCompletion(table, key, word) {
    for (let i = 4; i < key.length; i++) {
      const k = key.slice(0, i),
        list = table.get(k);
      if (!list) table.set(k, [word]);
      else if (list.length < 6 && !list.includes(word)) list.push(word);
    }
  }
  const stems = new Map();
  for (const word of frequency.keys()) {
    const s = signature(word);
    if (rank(word) <= 20000) addCompletion(completions, s, word);
    for (let i = 1; i <= s.length; i++) {
      const prefix = s.slice(0, i);
      if (!stems.has(prefix)) stems.set(prefix, word);
    }
  }
  const positions = new Map();
  (leftHand ? ['qwert', 'asdfg', 'zxcvb'] : ['yuiop', 'hjkl;', 'nm,./']).forEach((row, j) =>
    Array.from(row, (k, i) => positions.set(k, [i + [0, 0.25, 0.75][j], j])),
  );
  function distance(a, b) {
    const [x, y] = positions.get(a),
      [u, v] = positions.get(b);
    return Math.hypot(x - u, y - v);
  }
  // American and British spellings can explain the same mistyped key.
  // Only pool dictionary variants of productive -ize/-ise endings. Keep
  // both selectable and let unrelated repairs compete at their full score.
  function spellingFamily(word) {
    return word.toLowerCase().replace(/i[sz](e[ds]?|ing|ation[s]?|er[s]?)$/, 'iz$1');
  }
  function fixes(ctx, key, wide = false) {
    const scores = new Map();
    function test(s, cost) {
      if (s === key) return;
      for (const w of [...(learned.get(s) || []).map((o) => o.word), ...(index.get(s) || [])]) {
        const value = /^[A-Z]/.test(ctx.raw) ? w[0].toUpperCase() + w.slice(1) : w;
        const score =
          cost +
          Math.log(1 + Math.min(100000, rank(w))) * 0.19 -
          (learned.get(s)?.some((m) => m.word === w) ? 1.4 : 0);
        if (!scores.has(value) || scores.get(value) > score) scores.set(value, score);
      }
    }
    for (let i = 0; i <= key.length; i++) {
      const a = key.slice(0, i),
        b = key.slice(i);
      if (b) {
        test(a + b.slice(1), a.at(-1) === b[0] || b[0] === b[1] ? 0.65 : 1.5);
        if (b.length > 1) test(a + b[1] + b[0] + b.slice(2), 0);
      }
      for (const c of positions.keys()) {
        if (b) {
          const d = distance(c, b[0]);
          if (d > 0 && d < 1.3) test(a + c + b.slice(1), 0.5 + (d - 1) * 1.5);
          else if (wide && d >= 1.3 && d <= 2) test(a + c + b.slice(1), 4 + d);
        }
        test(a + c + b, c === a.at(-1) || c === b[0] ? 0.75 : 1.4);
      }
    }
    const chosen = inContext(ctx.prefix, [...scores.keys()]);
    const ranked = Array.from(scores.keys())
      .sort(
        (a, b) =>
          Number(b.toLowerCase() === chosen) - Number(a.toLowerCase() === chosen) ||
          scores.get(a) - scores.get(b),
      );
    const options = ranked.slice(0, 3);
    {
      // Demand a likely single slip and a clear margin over the runner-up.
      // A common short word, ambiguous stem or deliberate casing stays literal.
      const [first] = options;
      const second = first && !ctx.protected && key.length >= 8 && Number.isFinite(rank(first))
        ? ranked.find((w) => !Number.isFinite(rank(w)) || spellingFamily(w) !== spellingFamily(first))
        : options[1];
      const isolated = key.length >= 9 && !second && scores.get(first) <= 2.95;
      if (
        first &&
        (rank(first) <= 30000 || isolated) &&
        scores.get(first) <= 3.45 &&
        (!second || scores.get(second) - scores.get(first) >= 0.85)
      )
        options.confident = first;
    }
    return options;
  }
  function strongSignal(key) {
    if (learned.get(key)?.some((x) => x.explicit)) return true;
    if (key.length < 3 || rank(key) < 15000 || /^[.,;/]+$/.test(key)) return false;
    const word = index.get(key)?.[0];
    if (word && rank(word) < 18000) return true;
    return key.length >= 4 && rank(stems.get(key) || '') < 6500;
  }
  function complete(raw, prefix, ctx) {
    if (raw.length < 4 || ctx.protected || /[A-Z]/.test(raw.slice(1))) return null;
    const key = raw.toLowerCase(),
      saved = personalCompletions.get(key) || [];
    const matches = [...new Set([...saved, ...(completions.get(key) || [])])];
    if (!matches.length || learned.has(key)) return null;
    // A final comma can also mean C, as in "perfec". Preserve punctuation
    // after a known word and never expand an already valid word by default.
    if (ctx.tail && (ctx.known || !stems.has(key))) return null;
    const known = ctx.known && !ctx.tail;
    if (known && (rank(ctx.accept) < 3000 || rank(key) < 10000)) return null;
    const next = inContext(prefix, matches);
    const score = (w) =>
      Math.log(1 + Math.min(rank(w), 30000)) +
      (w.length - key.length) * 0.35 -
      (saved.includes(w) ? 2 : 0) -
      (next === w.toLowerCase() ? 5 : 0);
    const sorted = matches.map((w) => [w, score(w)]).sort((a, b) => a[1] - b[1]);
    const first = sorted[0][0],
      extra = first.length - key.length;
    const strong =
      !known &&
      key.length >= 5 &&
      extra <= Math.min(4, key.length - 2) &&
      (rank(first) <= 5000 || next === first.toLowerCase()) &&
      (!sorted[1] || sorted[1][1] - sorted[0][1] > 0.75);
    const options = sorted
      .slice(0, 3)
      .map(([w]) => (/^[A-Z]/.test(raw) ? w[0].toUpperCase() + w.slice(1) : w));
    const preview = known ? ctx.accept : options[0].slice(0, raw.length);
    const accept = strong ? options[0] : ctx.accept + ctx.tail;
    const choices = [...new Set([accept, ...options, ...(known ? ctx.options : []), raw])];
    return [preview, accept, ...choices];
  }
  // Keep readable letters on screen when a slip breaks the prefix.
  // This never commits a guess. A unique nearby prefix can resume the preview.
  function readable(raw) {
    const key = raw.toLowerCase();
    let end = key.length;
    while (end >= 4 && !stems.has(key.slice(0, end))) end--;
    if (end < 4) return raw;
    let display = stems.get(key.slice(0, end)).slice(0, end) + raw.slice(end);
    if (end >= 5 && end < key.length && key.length <= 24) {
      const candidates = new Set();
      let best = Infinity;
      for (let i = Math.max(3, end - 2); i <= end; i++) {
        for (const c of positions.keys()) {
          const d = distance(c, key[i]);
          if (!d || d >= 1.3 || d > best) continue;
          const word = stems.get(key.slice(0, i) + c + key.slice(i + 1));
          if (!word || word.length <= key.length) continue;
          if (d < best) {
            candidates.clear();
            best = d;
          }
          candidates.add(word.slice(0, key.length));
        }
      }
      if (candidates.size === 1) display = candidates.values().next().value;
    }
    return /^[A-Z]/.test(raw) ? display[0].toUpperCase() + display.slice(1) : display;
  }
  function readings(raw, prefix, normal, oneHand, mac) {
    const ctx = context(prefix, raw, normal, oneHand);
    if (!ctx) return [raw, raw, raw];
    const completion = complete(raw, prefix, ctx);
    let repairs;
    // Only repair unknown mirrored words. Allow a missed doubled letter
    // even when the stem was too rare for normal prefix completion.
    if (
      !ctx.known &&
      !ctx.tail &&
      raw.length >= 7 &&
      raw.length <= 24 &&
      ctx.raw === raw &&
      (!normal || /[;,./]/.test(raw)) &&
      !/[A-Z]/.test(raw.slice(1)) &&
      (!completion || completion[1] === raw)
    ) {
      repairs = fixes(ctx, raw.toLowerCase());
      const repair = repairs.confident;
      if (repair && (!completion || completion[3] === repair)) {
        const display = completion?.[0] ?? repair;
        return [display, repair, ...new Set([repair, raw, ...repairs, ...(completion?.slice(3) || [])])];
      }
    }
    if (completion) return completion;
    let preview = ctx.accept,
      fix = [];
    const k = ctx.raw.toLowerCase(),
      stem = stems.get(k);
    if (!ctx.protected && !ctx.tail) {
      if (
        stem &&
        ctx.accept === ctx.raw &&
        ((k.length === 1 && k !== 'i') ||
          (rank(k) > 25000 && rank(stem) < 10000 && !learned.has(k)) ||
          !ctx.known)
      )
        preview = stem.slice(0, k.length);
      if (!ctx.known && k.length >= 4) fix = repairs || fixes(ctx, k);
      if (/^[A-Z]/.test(raw)) preview = preview[0].toUpperCase() + preview.slice(1);
    }
    if (mac && ctx.protected && normal && !ctx.known && !ctx.tail && k.length >= 4 && k.length <= 16)
      fix = repairs || fixes(ctx, k);
    let options = [...new Set([ctx.accept, ...ctx.options.filter((t) => t !== ctx.raw), ...fix, ctx.raw])];
    if (ctx.accept === ctx.raw && fix.length) options = [ctx.raw, ...fix];
    let shown = preview + ctx.tail;
    if (shown === raw && !ctx.known && !ctx.protected && raw.length >= 5 && !/[A-Z]/.test(raw.slice(1)))
      shown = readable(raw);
    return [shown, ctx.accept + ctx.tail, ...options.map((x) => x + ctx.tail)];
  }
  function saved(raw) {
    return learned.get(raw.toLowerCase())?.find((m) => m.explicit)?.word;
  }
  // For rare exact readings, compare the nearest physical keys before
  // deciding that a real dictionary word rules out a typo.
  function nearby(raw, word, prefix) {
    if (
      raw.length < 4 ||
      raw.length > 8 ||
      raw === word ||
      rank(word) <= 30000 ||
      !keyPattern.test(raw) ||
      /[;,./]$/.test(raw) ||
      signature(word) !== raw ||
      learned.has(raw) ||
      inContext(prefix, [word])
    )
      return [];
    let best = '',
      runner = '';
    for (let i = 0; i < raw.length; i++) {
      for (const c of positions.keys()) {
        if (c === raw[i] || distance(c, raw[i]) >= 1.3) continue;
        const key = raw.slice(0, i) + c + raw.slice(i + 1);
        for (const candidate of index.get(key) || []) {
          if (rank(candidate) < rank(best)) {
            runner = best;
            best = candidate;
          } else if (rank(candidate) < rank(runner)) runner = candidate;
        }
      }
    }
    if (rank(best) > 3000) return [];
    const code = signature(best),
      i = Array.from(raw).findIndex((c, i) => c !== code[i]);
    // Only switch without phrase evidence on a clear same-row punctuation
    // slip inside the word. Leave the exact reading one tap away.
    const decisive =
      i > 0 &&
      /[;,./]/.test(raw[i]) &&
      distance(raw[i], code[i]) === 1 &&
      rank(best) < 1000 &&
      rank(best) * 4 < rank(runner) &&
      rank(best) * 80 < rank(word);
    return decisive ? [best, word] : [word, best];
  }
  // Look up alternatives in the existing signature index, never scan the
  // dictionary on a keystroke. Each rule covers just one intended letter.
  let substitutions = new Map(),
    omissions = new Map();
  let missedRepeats = false;
  function setPractice(weights, skips, repeats = false, votes = {}) {
    readingVotes = new Map(Object.entries(votes).filter(([id, n]) =>
      /^v1\.\d{1,5}\.\d{1,5}$/.test(id) && Number.isSafeInteger(n) && n >= 3));
    learnedNext.clear();
    for (const [id, count] of readingVotes) {
      const [, prev, chosen] = id.split('.');
      const prior = common[Number(prev) - 1], word = common[Number(chosen) - 1];
      if (!prior || !word) continue;
      const best = learnedNext.get(prior);
      if (!best || count > best.count) learnedNext.set(prior, { word, count });
      else if (count === best.count) best.word = '';
    }
    missedRepeats = repeats;
    substitutions = new Map();
    for (const [token, weight] of Object.entries(weights)) {
      const [letter, pressed] = token;
      if (
        token.length !== 2 ||
        !/^[a-z]$/.test(letter) ||
        !positions.has(pressed) ||
        !Number.isFinite(weight) ||
        weight < 0.1 ||
        weight > 1
      )
        continue;
      if (!substitutions.has(pressed)) substitutions.set(pressed, []);
      substitutions.get(pressed).push({ letter, expected: signature(letter), weight });
    }
    omissions = new Map(
      Object.entries(skips).filter(
        ([raw, w]) =>
          typeof w === 'string' && /^[a-z]+$/.test(w) && signature(w).slice(1) === raw && rank(w) <= 10000,
      ),
    );
  }
  function practiced(key) {
    const candidates = [];
    for (let i = 0; i < key.length; i++) {
      for (const rule of substitutions.get(key[i]) || []) {
        const alternative = key.slice(0, i) + rule.expected + key.slice(i + 1);
        for (const w of index.get(alternative) || []) {
          if (w[i] === rule.letter && rank(w) <= 10000)
            candidates.push([w, rule.weight / Math.sqrt(rank(w))]);
        }
      }
    }
    candidates.sort((a, b) => b[1] - a[1]);
    if (candidates[0] && (!candidates[1] || candidates[0][1] >= 2 * candidates[1][1]))
      return candidates[0][0];
  }
  // A missed repeat can be two different letters, as in W + O.
  // These choices never affect the default or its displayed stem.
  function practiceOptions(key) {
    const options = new Set();
    if (omissions.has(key)) options.add(omissions.get(key));
    if (missedRepeats && key.length >= 3 && key.length <= 12) {
      const doubled = [];
      for (let i = 0; i < key.length; i++) {
        const full = key.slice(0, i) + key[i] + key.slice(i);
        for (const w of index.get(full) || []) if (rank(w) <= 10000) doubled.push(w);
      }
      for (const w of doubled.sort((a, b) => rank(a) - rank(b))) options.add(w);
    }
    return [...options].slice(0, 2);
  }
  // Try one skipped interior key against the existing folded dictionary.
  // At most 13 gaps × 15 keys. Doubled and terminal keys are separate cases.
  function dictionaryRecovery(key, current) {
    if (
      key.length < 4 || key.length > 14 || !keyPattern.test(key) || /[;,./]$/.test(key) ||
      learned.has(key) || (index.get(key) || []).some(w => rank(w) <= 3000)
    ) return null;
    let best, first = Infinity, second = Infinity;
    for (let i = 1; i < key.length; i++) {
      const before = key.slice(0, i), after = key.slice(i);
      // The first five layout entries are digits.
      for (let j = 5; j < active.length; j++) {
        const missing = active[j];
        if (missing === key[i - 1] || missing === key[i]) continue;
        const matches = index.get(before + missing + after);
        if (!matches) continue;
        for (const word of matches) {
          const r = rank(word);
          if (r > 10000) continue;
          if (r < first) {
            second = first;
            first = r;
            best = word;
          } else if (r < second) second = r;
        }
      }
    }
    // Twice the inverse-square-root score requires a fourfold rank gap.
    if (!best || first > 3000 || second < 4 * first) return null;
    const existing = rank(current);
    if (existing <= 10000 && existing < 8 * first) return null;
    return best;
  }
  // Keep cant, wont, its, lets, were, well and other real words intact.
  const negatives = new Set([
    'doesnt', 'didnt', 'dont', 'isnt', 'arent', 'wasnt', 'werent', 'havent',
    'hasnt', 'hadnt', 'shouldnt', 'couldnt', 'wouldnt', 'mustnt', 'neednt',
  ]);
  const contractions = new Map();
  for (const spelling of [
    ...Array.from(negatives, w => w.slice(0, -1) + "'t"),
    "you're", "you've", "you'll", "you'd", "we've", "they're", "they've", "they'll", "they'd",
    "she's", "he's", "what's", "who's", "where's", "that's", "there's", "here's", "how's",
    "should've", "would've", "could've", "might've", "must've", "I've",
  ]) {
    const plain = spelling.replace("'", '').toLowerCase();
    contractions.set(signature(plain), { plain, spelling });
  }
  function decode(raw, prefix, normal, oneHand, mac = false, previous = '', learnRepairs = true, apostrophes = true) {
    const result = readings(raw, prefix, normal, oneHand, mac);
    if (!mac || normal || raw.length < 2 || /[A-Z]/.test(raw.slice(1))) return result;
    const key = raw.toLowerCase(),
      name = saved(raw);
    const format = (w) => (/^[A-Z]/.test(raw) ? w[0].toUpperCase() + w.slice(1) : w);
    if (name) return [name, name, ...new Set([name, ...result.slice(2), raw])];
    let [shown, word, ...options] = result;
    // Widen the search only when no nearby repair or completion survived.
    if (
      options.length === 1 &&
      word === raw &&
      key.length >= 7 &&
      key.length <= 20 &&
      keyPattern.test(key) &&
      !index.has(key) &&
      !stems.has(key) &&
      !/[;,./]$/.test(key)
    ) {
      options.push(...fixes({ raw, prefix }, key, true));
    }
    // A sole common word with one wrong key is stronger than an unknown
    // literal. Don't replace a viable stem, name, punctuation or an exact word.
    // Six-key words need a neighboring key. Longer words allow a wider slip.
    if (
      word === raw &&
      options.length === 2 &&
      options[0] === raw &&
      key.length >= 6 &&
      key.length <= 20 &&
      keyPattern.test(key) &&
      !/[;,./]$/.test(key) &&
      !index.has(key) &&
      !learned.has(key) &&
      !stems.has(key) &&
      !personalCompletions.has(key)
    ) {
      const pick = options[1],
        code = signature(pick.toLowerCase());
      if (rank(pick) <= 10000 && code.length === key.length) {
        const i = Array.from(key).findIndex((c, j) => c !== code[j]);
        if (
          i >= 0 &&
          code.slice(i + 1) === key.slice(i + 1) &&
          positions.has(code[i]) &&
          distance(key[i], code[i]) <= (key.length === 6 ? 1.3 : 2)
        ) {
          shown = word = pick;
          options = [pick, raw];
        }
      }
    }
    if (
      learnRepairs &&
      key.length >= 4 &&
      key.length <= 24 &&
      keyPattern.test(key) &&
      !/[;,./]$/.test(key) &&
      !learned.has(key)
    ) {
      if (word === raw && !index.has(key) && substitutions.size) {
        const candidate = practiced(key);
        if (candidate) {
          shown = word = format(candidate);
          options = [...new Set([word, ...options])];
        }
      }
    }
    // When an ambiguous prefix briefly matches an obscure abbreviation,
    // continue the visible stem if a real completion still supports it.
    if (
      word === raw &&
      rank(raw) > 25000 &&
      !/[;,./]$/.test(key) &&
      previous.length === key.length - 1 &&
      key.length >= 3 &&
      !learned.has(key)
    ) {
      const candidates = [...options.slice(1), ...(personalCompletions.get(key) || []), stems.get(key)];
      const next = candidates.find(
        (w) =>
          w &&
          w.length > key.length &&
          signature(w.toLowerCase()).startsWith(key) &&
          w.toLowerCase().startsWith(previous.toLowerCase()),
      );
      if (next) shown = format(next.slice(0, key.length));
    }
    if (
      learnRepairs &&
      (missedRepeats || omissions.size) &&
      keyPattern.test(key) &&
      !/[;,./]$/.test(key) &&
      !learned.has(key) &&
      (word === raw || rank(word) > 3000) &&
      !inContext(prefix, [word])
    ) {
      const extra = practiceOptions(key).map(format);
      if (extra.length) options = [...new Set([word, ...extra, ...options])];
    }
    const candidate = apostrophes && contractions.get(key);
    if (candidate && !learned.has(key)) {
      const { plain, spelling } = candidate;
      // A different exact reading (e.g. "eve" vs "I've") keeps its rank.
      const won = word.toLowerCase() === plain;
      const unopposed = word === raw && (index.get(key) || []).every(w => w === plain);
      const contraction = format(spelling);
      if (won || unopposed)
        return [contraction, contraction, ...new Set([contraction, format(plain), ...options, raw])];
      if (options.includes(format(plain))) options = options.map(w => w === format(plain) ? contraction : w);
    }
    return [shown, word, ...options];
  }
  // A smaller frequency rank means a more common word. Keep visibility
  // independent of acceptance so hiding the panel cannot change Space.
  function confidence(raw, word, options, contextual, adaptive = false) {
    const key = raw.toLowerCase(),
      w = word.toLowerCase(),
      code = signature(w);
    if (saved(raw) === word) return 2;
    if (
      (missedRepeats || omissions.size) &&
      practiceOptions(key).some(
        (candidate) => candidate !== w && options.some((option) => option.toLowerCase() === candidate),
      )
    )
      return 0;
    if (!code.startsWith(key) || !Number.isFinite(rank(w))) return 0;
    const exact = code === key;
    // Only visibility changes. Leave measured confidence and Space alone.
    if (adaptive && exact && key.length >= 3 && rank(w) <= 10000) {
      const alternatives = options.filter(other =>
        other.toLowerCase() !== w && rank(other) <= 10000 && signature(other.toLowerCase()) === key);
      if (alternatives.length) return alternatives.length === 1 && alternatives[0] === options[1] ? 1 : 0;
    }
    const rivals = options.filter((other) => {
      const name = other.toLowerCase();
      if (name === w || rank(name) > Math.min(20000, Math.max(1500, rank(w) * 8))) return false;
      const s = signature(name);
      return exact ? s === key : s.startsWith(key);
    });
    // A common word with the same stem and a mirrored final letter
    // deserves a visible choice even when frequency strongly favors one.
    const other = options[1]?.toLowerCase();
    if (
      exact && key.length >= 3 && other && other !== w && rank(other) <= 10000 &&
      other.slice(0, -1) === w.slice(0, -1) && signature(other) === key
    )
      return rivals.length >= 2 ? 0 : 1;
    if (contextual && exact && key.length >= 3 && rank(w) <= 10000) return 2;
    if (rank(w) > 20000 || rivals.length >= 2) return 0;
    if (rivals.length || rank(w) > 10000) return 1;
    return 2;
  }
  function continuations(prefix) {
    const before = prefix.trim().toLowerCase().split(/\s+/).slice(-8);
    const ranked = new Map();
    for (const { before: context, after, personal } of nextPhrases.get(before.at(-1)) || []) {
      const n = overlap(before, context);
      if (n >= Math.min(2, before.length))
        ranked.set(after, Math.max(ranked.get(after) || 0, n * 10 + (personal ? 2 : 0)));
    }
    // Only a unique repeated choice can supplement next-word predictions.
    // Specific phrases and explicit user examples keep priority.
    const personal = learnedNext.get(before.at(-1))?.word;
    if (personal && !ranked.has(personal)) ranked.set(personal, 11);
    return [...ranked]
      .sort((a, b) => b[1] - a[1])
      .slice(0, 12)
      .map((x) => x[0]);
  }
  // Two different letters can share a physical key (e.g. G and H).
  // Rescue one displaced half of the pair only when no regular reading
  // survives and one very common spelling dominates all one-key neighbors.
  function restoredPair(key) {
    if (key.length < 6 || key.length > 20 || !keyPattern.test(key) || !/^[a-z]+$/.test(key) ||
        index.has(key) || stems.has(key) || learned.has(key) || personalCompletions.has(key)) return '';
    let best = '', other = Infinity;
    for (let i = 0; i < key.length; i++) {
      for (const c of positions.keys()) {
        if (c === key[i]) continue;
        const fixed = key.slice(0, i) + c + key.slice(i + 1);
        if (learned.has(fixed)) return '';
        for (const word of index.get(fixed) || []) {
          const repeats = i > 0 && (c === key[i - 1] || c === key[i + 1]);
          if (repeats && rank(word) <= 2000 && rank(word) < rank(best)) {
            other = Math.min(other, rank(best));
            best = word;
          } else {
            other = Math.min(other, rank(word));
          }
        }
      }
    }
    return best && other > Math.max(10000, 20 * rank(best)) ? best : '';
  }
  function transposedReading(word, choices) {
    if (word.length < 6 || !keyPattern.test(word) || index.has(word) || learned.has(word)) return '';
    const swaps = new Set();
    for (let i = 1; i < word.length; i++) {
      if (word[i - 1] === word[i]) continue;
      const key = word.slice(0, i - 1) + word[i] + word[i - 1] + word.slice(i + 1);
      for (const value of index.get(key) || []) {
        if (rank(value) <= 10000) swaps.add(value);
      }
    }
    return swaps.size === 1 && swaps.has(choices[0]) ? choices[0] : '';
  }
  return {
    // Offline replay builds can supply a separate experiment module.
    ...(typeof legacyReview === 'function' ? legacyReview({learned, signature, rank, inContext, index, positions, distance, preferredReading, collisionChoice, phrases, leftHand, fixes, keyPattern, frequency, negatives, restoredPair}) : {}),
    transposedReading,
    restoredPair,
    decode,
    dictionaryRecovery,
    setPractice,
    voteID,
    // Reconsider hand detection only for a rare spelling that maps
    // exactly to a much more frequent short word. Ranks start at one.
    shortOpening(raw) {
      const key = raw.toLowerCase();
      if (key.length < 2 || key.length > 3 || !keyPattern.test(key) ||
          rank(key) <= 4000 || saved(key) || /[A-Z]/.test(raw.slice(1))) return false;
      const first = index.get(key)?.[0];
      return !!first && rank(first) <= 200 && rank(first) * 40 < rank(key);
    },
    commonAlternatives(raw) {
      if (learned.has(raw) || raw.length < 3) return [];
      const words = (index.get(raw) || []).filter(w => rank(w) <= 10000);
      return words.length >= 2 ? words.slice(0, 4) : [];
    },
    nearby,
    continuations,
    confidence,
    phraseChoice(prefix, options) {
      const exact = index.get(signature(options[0]?.toLowerCase() || '')) || [];
      return inContext(prefix, options, 2) || preferredReading(prefix, exact) || collisionChoice(prefix, exact);
    },
    saved,
    knownWord(word) {
      return Number.isFinite(rank(word));
    },
    vocabularyWord(word) {
      const lower = word.toLowerCase();
      return (
        frequency.has(lower) || !!learned.get(signature(lower))?.some((m) => m.word.toLowerCase() === lower)
      );
    },
    canExtend(raw) {
      const key = raw.toLowerCase();
      return stems.has(key) || learned.has(key) || personalCompletions.has(key);
    },
    unresolved(raw) {
      return !index.has(raw.toLowerCase()) && !learned.has(raw.toLowerCase());
    },
    unknown(raw) {
      return !frequency.has(raw.toLowerCase()) && raw.length >= 4;
    },
    setWords(text) {
      learn(text);
      indexPhrases(text);
    },
  };
}
