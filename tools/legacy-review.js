// Offline comparison tools only. Never copied into the app or keyboard.
function legacyReview({learned, signature, rank, inContext, index, positions, distance, preferredReading, collisionChoice, phrases, leftHand, fixes, keyPattern, frequency, negatives, restoredPair}) {
  // Sentence review only. Search the existing indexes, never the full lexicon.
  // Keep dictionary spellings distinct from accidental strings of folded keys.
  const commonSwaps = new Map(Object.entries({
    teh: 'the', thta: 'that', adn: 'and', recieve: 'receive', wnat: 'want',
    freind: 'friend', recomend: 'recommend', thier: 'their', sucess: 'success',
  }));
  function reviewRule(word) {
    return learned.has(signature(word)) ? undefined : commonSwaps.get(word);
  }
  // A real word needs stronger evidence than an unknown key sequence.
  // Search one spelling edit or one dropped mirrored key, including a
  // missing initial. Do not disturb frequent words or personal examples.
  function knownReviewOptions(word, prefix, extended) {
    const current = rank(word);
    if (word.length < 4 || current < 4000 || inContext(prefix, [word], 2)) return [];
    const code = signature(word);
    const picks = new Map();
    function offer(value, cost) {
      const r = rank(value);
      if (value === word || r > current / 4 || r > 10000 || learned.has(signature(value))) return;
      const score = Math.log(1 + r) * 0.2 + cost;
      if (!picks.has(value) || picks.get(value) > score) picks.set(value, score);
    }
    for (const value of index.get(code) || []) offer(value, 0.2);
    for (let i = 0; i <= word.length; i++) {
      const a = word.slice(0, i), b = word.slice(i);
      // A rarer verb can become an unrelated common word by dropping
      // its initial. Only consider that deletion for a doubled initial.
      if (b && (!extended || i > 0 || b[0] === b[1])) offer(a + b.slice(1), 0.6);
      if (b.length > 1) offer(a + b[1] + b[0] + b.slice(2), 0.1);
      for (const c of 'abcdefghijklmnopqrstuvwxyz') {
        offer(a + c + b, 0.35);
        // For substitutions, require neighboring physical keys on the
        // active half. Distant keys can still qualify through an omission.
        if (b && distance(signature(c), code[i]) < 1.3) offer(a + c + b.slice(1), 0.55);
      }
      for (const c of positions.keys()) {
        const key = code.slice(0, i) + c + code.slice(i);
        for (const value of index.get(key) || []) offer(value, 0.85);
      }
    }
    return [...picks.keys()].sort((a, b) => picks.get(a) - picks.get(b)).slice(0, 3);
  }
  // Compare common spellings only if they use exactly the same keys.
  // Never override a personal word, a learned preference or matching phrase.
  function reviewMirrors(word, prefix = '', next = '') {
    if (word.length < 4 || rank(word) >= 4000) return [];
    const key = signature(word);
    if (learned.has(key)) return [];
    const group = (index.get(key) || []).filter(w => rank(w) <= 10000);
    if (group.length < 2 || !group.includes(word)) return [];
    if (inContext(prefix, [word], 2) || preferredReading(prefix, group) === word ||
        collisionChoice(prefix, group) === word) return [];
    const prior = prefix.trim().toLowerCase().split(/\s+/).at(-1);
    if (phrases.get(prior)?.get(word)?.personal || phrases.get(word)?.get(next)?.personal) return [];
    return group.slice(0, 4);
  }
  // A displayed fragment may contain both decoded letters and physical keys.
  // Use the same folded index as the live decoder, only at a sentence boundary.
  function reviewFragment(word, prefix) {
    if (!/^[a-z;,.]{5,20}$/.test(word) || !/[;,.]/.test(word) || /[;,.]$/.test(word)) return [];
    if (leftHand || learned.has(signature(word))) return [];
    // Two ordinary words joined by punctuation are not a folded draft.
    const parts = word.split(/[.,;]/);
    if (parts.length === 2 && parts.every(part => part.length >= 2 && rank(part) < 10000)) return [];
    // Keep domain-like tokens out. A dot in a folded ending must be an
    // X/Z position followed by one key or the physical -ing suffix.
    if (word.includes('.') && !/^[a-z;,]{4,}\.(?:[yuiophjklnm]|inh)$/.test(word)) return [];
    const key = signature(word);
    const valid = w => rank(w) <= 65000 && !learned.has(signature(w)) &&
      (!word.includes('.') || (w.length === word.length && /[xz]/.test(w[word.indexOf('.')])));
    const exact = (index.get(key) || []).filter(valid);
    if (exact.length) return exact.slice(0, 3);
    const matches = fixes({ raw: key, prefix }, key).filter(valid);
    if (matches.length) return matches;
    // One stray key and one adjacent punctuation slip, only on long,
    // punctuation-heavy drafts with a unique common reading.
    if (key.length < 8 || word.replace(/[a-z]/g, '').length < 2) return [];
    const double = new Set();
    for (let i = 1; i < key.length - 1; i++) {
      if (!',;.'.includes(key[i])) continue;
      for (const c of positions.keys()) {
        if (c === key[i] || distance(c, key[i]) >= 1.3) continue;
        const swap = key.slice(0, i) + c + key.slice(i + 1);
        for (let j = 1; j < key.length - 1; j++) {
          if (j === i) continue;
          for (const w of index.get(swap.slice(0, j) + swap.slice(j + 1)) || []) {
            if (rank(w) <= 5000 && valid(w)) double.add(w);
          }
        }
      }
    }
    return double.size === 1 ? [...double] : [];
  }
  // An accidental repeat can replace a distant key. Search just the
  // doubled positions, and only accept a unique, frequent dictionary hit.
  function repeatReading(key) {
    if (key.length < 5 || !/^[a-z;,]+$/.test(key) || !/[;,]/.test(key) ||
        /[;,]$/.test(key) || index.has(key)) return;
    const parts = key.split(/[;,]/);
    if (parts.length === 2 && parts.some(p => p.length >= 3) &&
        parts.every(p => p.length >= 2 && rank(p) < 10000)) return;
    const matches = new Set();
    for (let i = 1; i < key.length; i++) {
      if (key[i] !== key[i - 1] && key[i] !== key[i + 1]) continue;
      for (const c of positions.keys()) {
        const swap = key.slice(0, i) + c + key.slice(i + 1);
        for (const w of index.get(swap) || []) {
          if (rank(w) <= 3000) matches.add(w);
        }
      }
    }
    if (matches.size === 1) {
      const [word] = matches;
      if (!learned.has(signature(word))) return word;
    }
  }
  // A transposition plus one slip can hide a contracted auxiliary.
  // Offer it to the sentence reviewer only, with a subject on the left.
  function reviewNegative(word, prefix) {
    if (word.length < 6 || !keyPattern.test(word) || frequency.has(word) ||
        learned.has(word) || index.has(word)) return;
    const subject = prefix.trim().toLowerCase().match(
      /(?:^|\s)(he|she|it|this|that|they|we|you|i)(?: (?:still|just|really|also|probably|even)){0,2}$/);
    if (!subject) return;
    const singular = /^(he|she|it|this|that)$/.test(subject[1]);
    const matches = new Set();
    for (const plain of negatives) {
      const key = signature(plain);
      if (key.length !== word.length || key[0] !== word[0] || key.at(-1) !== word.at(-1) ||
          learned.has(key) || (singular && /^(dont|arent|havent|werent)$/.test(plain)) ||
          (!singular && /^(doesnt|isnt|hasnt)$/.test(plain))) continue;
      for (let i = 1; i < key.length - 2; i++) {
        if (word[i] !== key[i + 1] || word[i + 1] !== key[i] || key[i] === key[i + 1]) continue;
        const swapped = word.slice(0, i) + word[i + 1] + word[i] + word.slice(i + 2);
        if (Array.from(swapped).filter((c, j) => c !== key[j]).length <= 1)
          matches.add(plain.slice(0, -1) + "'t");
      }
    }
    if (matches.size === 1) return [...matches][0];
  }
  function reviewOptions(token, prefix = '', includeKnown = false, extended = false) {
    const word = token.toLowerCase();
    if (!/^[a-z;,./]{3,20}$/.test(word) || learned.has(signature(word))) return [];
    if (frequency.has(word)) return includeKnown ? knownReviewOptions(word, prefix, extended) : [];
    if (word.length < 4) return [];
    const picks = new Map();
    const offer = (value, cost) => {
      const r = rank(value);
      if (r > 50000 || value === word) return;
      const score = Math.log(1 + r) * 0.17 + cost;
      if (score < (picks.get(value) ?? Infinity)) picks.set(value, score);
    };
    if (/^[a-z]+$/.test(word)) {
      for (let i = 0; i <= word.length; i++) {
        const a = word.slice(0, i), b = word.slice(i);
        if (b) offer(a + b.slice(1), b[0] === b[1] ? 0.1 : 0.6);
        if (b.length > 1) offer(a + b[1] + b[0] + b.slice(2), 0);
        for (const c of 'abcdefghijklmnopqrstuvwxyz') {
          offer(a + c + b, 0.5);
          if (b) offer(a + c + b.slice(1), 0.8);
        }
      }
    }
    if (extended && /^[a-z]{5,}$/.test(word) && !picks.size) {
      for (const w of index.get(signature(word)) || []) offer(w, 0);
    }
    if (keyPattern.test(word)) {
      for (const w of index.get(word) || []) offer(w, 0);
      for (const w of fixes({ raw: word, prefix }, word)) offer(w, 0.7);
      if (extended && ![...picks.keys()].some(w => rank(w) <= 10000)) {
        const repeat = repeatReading(word);
        if (repeat && [...picks.keys()].every(w => rank(w) > 20 * rank(repeat))) return [repeat];
      }
    }
    if (extended && !picks.size) {
      const pair = restoredPair(word);
      if (pair) return [pair];
    }
    const sorted = [...picks.keys()].sort((a, b) => picks.get(a) - picks.get(b));
    // A very rare reading can distract the model from a common single slip.
    if (sorted.length && rank(sorted[0]) <= 500) {
      return sorted.filter(w => rank(w) <= 100 * rank(sorted[0])).slice(0, 4);
    }
    return sorted.slice(0, 4);
  }
  // Informal -in spellings can be present in the lexicon themselves.
  function droppedG(word) {
    return /^[a-z]{4,}in$/.test(word) && rank(word) > 5000 && rank(word + 'g') <= 2000 &&
      !learned.has(signature(word)) && !learned.has(signature(word + 'g'));
  }
  return {
    droppedG,
    reviewRule,
    reviewNegative,
    reviewFragment,
    negativeContraction: word => negatives.has(word) ? word.slice(0, -1) + "'t" : undefined,
    reviewMirrors,
    reviewOptions,
  };
}
