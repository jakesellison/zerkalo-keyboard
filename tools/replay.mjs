// Offline only. No model state is loaded by the app or written into History.
import { readFileSync, readdirSync, writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { homedir } from 'node:os';
import { pathToFileURL } from 'node:url';

const pairs = Object.fromEntries([...'qwertasdfgzxcvb'].map((c, i) => [c, 'poiuy;lkjh/.,mn'[i]]));
const keys = (word) => [...word].map((c) => pairs[c] || c).join('');
const positions = new Map();
['yuiop', 'hjkl;', 'nm,./'].forEach((row, y) =>
  [...row].forEach((key, x) => positions.set(key, [x + [0, 0.25, 0.75][y], y])),
);
function neighbors(a, b) {
  const [x, y] = positions.get(a),
    [u, v] = positions.get(b);
  return Math.hypot(x - u, y - v) < 1.3;
}

export function history(folder) {
  const sessions = [];
  for (const entry of readdirSync(folder, { withFileTypes: true })) {
    if (!entry.isFile() || !/^Zerkalo-20.*\.json$/.test(entry.name)) continue;
    const { test, trials } = JSON.parse(readFileSync(join(folder, entry.name), 'utf8'));
    if (!test?.completedAt || !test.passage || !trials?.length) continue;
    if (!Number.isFinite(Date.parse(test.completedAt))) throw Error('Invalid date');
    const targets = test.passage.toLowerCase().trim().split(/\s+/);
    if (
      targets.length !== trials.length ||
      trials.some((t, i) => t.target?.toLowerCase() !== targets[i] || (t.hand ?? 'Right') !== 'Right')
    )
      continue;
    sessions.push({ time: test.completedAt, trials });
  }
  sessions.sort((a, b) => Date.parse(a.time) - Date.parse(b.time));
  const seen = new Set();
  return sessions.filter(({ trials }) => {
    if (trials.some((t) => seen.has(t.id))) return false;
    for (const t of trials) {
      if (!t.id || seen.has(t.id)) throw Error('Missing or duplicate trial ID');
      seen.add(t.id);
    }
    return true;
  });
}

// Learn letter-specific substitutions only from unambiguous alignments.
// Count at most one attempted word per trial, even if the user reopened it.
export function train(sessions) {
  const counts = {},
    support = new Map();
  let aligned = 0,
    attempts = 0;
  for (const { time, trials } of sessions)
    for (const t of trials) {
      attempts++;
      const word = t.target.toLowerCase(),
        raw = t.raw.toLowerCase(),
        expected = keys(word);
      if (
        t.offHandKeys ||
        !/^[a-z]+$/.test(word) ||
        raw.length !== word.length ||
        [...raw].some((key) => !positions.has(key)) ||
        [...expected].filter((key, i) => raw[i] !== key).length > 1
      )
        continue;
      aligned++;
      for (let i = 0; i < word.length; i++) {
        const letter = word[i],
          key = raw[i];
        const row = (counts[letter] ??= {});
        row[key] = (row[key] ?? 0) + 1;
        const id = letter + key;
        if (!support.has(id)) support.set(id, new Set());
        support.get(id).add(time);
      }
    }
  const rules = [];
  for (const [letter, row] of Object.entries(counts)) {
    const total = Object.values(row).reduce((sum, n) => sum + n, 0);
    for (const [key, n] of Object.entries(row)) {
      const runs = support.get(letter + key).size;
      // Four pseudo-observations for the usual mapping reduce small-sample noise.
      const weight = n / (total + 4);
      if (key !== keys(letter) && runs >= 2 && weight >= 0.1)
        rules.push({ letter, usual: keys(letter), key, n, total, runs, weight });
    }
  }
  return {
    layout: 'right',
    sessions: sessions.length,
    through: sessions.at(-1)?.time,
    attempts,
    aligned,
    counts,
    rules,
  };
}

export function lexicon(words) {
  const exact = new Set(),
    pool = new Map();
  words.forEach((word, i) => {
    if (!/^[a-z]+$/.test(word)) return;
    const code = keys(word);
    exact.add(code);
    if (i >= 10000) return;
    if (!pool.has(word.length)) pool.set(word.length, []);
    pool.get(word.length).push({ code, word, rank: i + 1 });
  });
  return { exact, pool };
}

// One-key substitutions at commit time. Never consult a passage or target.
// The recorded first guess preserves Lab context and on-device suggestions.
export function propose({ raw, guess }, profile, dict, generic = false) {
  if (raw !== guess || !/^[yuiophjkl;nm,./]{4,24}$/.test(raw) || /[.,;/]$/.test(raw) || dict.exact.has(raw))
    return guess;
  const options = [];
  for (const { word, code, rank } of dict.pool.get(raw.length) ?? []) {
    let mismatch = -1;
    for (let i = 0; i < code.length; i++)
      if (code[i] !== raw[i]) {
        if (mismatch !== -1) {
          mismatch = -2;
          break;
        }
        mismatch = i;
      }
    if (mismatch < 0) continue;
    const rule = profile.rules.find((r) => r.letter === word[mismatch] && r.key === raw[mismatch]);
    const prior = rule?.weight ?? (generic && neighbors(raw[mismatch], code[mismatch]) ? 0.02 : 0);
    if (prior) options.push({ word, score: prior / Math.sqrt(rank) });
  }
  options.sort((a, b) => b.score - a.score);
  if (!options.length || (options[1] && options[0].score < 2 * options[1].score)) return guess;
  return options[0].word;
}

export function evaluate(sessions, profile, dict) {
  if (sessions.some((s) => Date.parse(s.time) <= Date.parse(profile.through)))
    throw Error('Evaluation overlaps training');
  const empty = { rules: [] };
  const rows = [];
  for (const { trials } of sessions)
    for (const t of trials) {
      // Reopening a committed word preserves the original guess in Lab.
      const event = t.steps.find((s) => ['Space', 'Return', 'Auto', 'Esc'].includes(s.key));
      const input = { raw: event?.raw ?? '', guess: t.guess };
      const predict = (model, generic) =>
        event?.key === 'Esc' || t.offHandKeys || t.reason === 'Personal dictionary'
          ? input.guess
          : propose(input, model, dict, generic);
      const out = {
        stock: t.guess,
        generic: predict(empty, true),
        personal: predict(profile, false),
        combined: predict(profile, true),
      };
      rows.push({ target: t.target.toLowerCase(), out, accepted: t.chosen.toLowerCase() });
    }
  const score = {};
  for (const model of ['stock', 'generic', 'personal', 'combined']) {
    let correct = 0,
      rescued = 0,
      regressed = 0,
      changes = 0;
    const byTarget = new Map();
    for (const { target, out } of rows) {
      const hit = out[model].toLowerCase() === target;
      const wasHit = out.stock.toLowerCase() === target;
      correct += Number(hit);
      rescued += Number(hit && !wasHit);
      regressed += Number(!hit && wasHit);
      changes += Number(out[model] !== out.stock);
      const group = byTarget.get(target) ?? [0, 0];
      group[0] += Number(hit);
      group[1]++;
      byTarget.set(target, group);
    }
    const macro = [...byTarget.values()].reduce((sum, [hits, n]) => sum + hits / n, 0) / byTarget.size;
    score[model] = { correct, rescued, regressed, changes, accuracy: correct / rows.length, macro };
  }
  const changes = rows
    .filter(({ out }) => Object.values(out).some((w) => w !== out.stock))
    .map(({ target, out }) => ({ target, ...out }));
  return {
    sessions: sessions.length,
    words: rows.length,
    distinct: new Set(rows.map((r) => r.target)).size,
    actualAccepted: rows.filter((r) => r.accepted === r.target).length,
    score,
    changes,
  };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [cutoff, end, dir] = process.argv.slice(2);
  if (!dir || !(Date.parse(cutoff) < Date.parse(end)))
    throw Error('Provide training cutoff, evaluation cutoff and a new private output folder');
  const sessions = history(join(homedir(), 'Library/Application Support/Zerkalo Lab/Tests'));
  const earlier = sessions.filter((s) => Date.parse(s.time) <= Date.parse(cutoff));
  const later = sessions.filter(
    (s) => Date.parse(s.time) > Date.parse(cutoff) && Date.parse(s.time) <= Date.parse(end),
  );
  const future = sessions.filter((s) => Date.parse(s.time) > Date.parse(end));
  if (!earlier.length || !later.length) throw Error('Need both training and evaluation sessions');
  const model = train(earlier);
  const dict = lexicon(
    readFileSync(new URL('../engine/words.txt', import.meta.url), 'utf8')
      .trim()
      .split(/\s+/),
  );
  const result = evaluate(later, model, dict);
  const validation = future.length ? evaluate(future, model, dict) : null;
  mkdirSync(dir, { mode: 0o700 });
  for (const [name, data] of Object.entries({ model, result, validation })) {
    if (data)
      writeFileSync(join(dir, name + '.json'), JSON.stringify(data, null, 2) + '\n', {
        mode: 0o600,
        flag: 'wx',
      });
  }
  // Keep individual words and corrections in the private output files.
  console.log({ ruleCount: model.rules.length, aligned: model.aligned, attempts: model.attempts });
  for (const [name, run] of Object.entries({ result, validation })) {
    if (run) console.log(name, JSON.stringify(run.score, null, 2));
  }
}
