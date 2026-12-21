// Offline only. No access to saved exercises, personal words or editor text.
import { readFileSync, writeFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import { createHash } from 'node:crypto';
import { strict as assert } from 'node:assert';
const root = new URL('../../', import.meta.url);
const path = s => new URL('build/context/' + s, root);
const load = s => JSON.parse(readFileSync(path(s), 'utf8'));
const save = (s, obj) => writeFileSync(path(s), JSON.stringify(obj) + '\n');
const source = readFileSync(new URL('engine/engine.js', root), 'utf8');
const make = runInNewContext(source + '\nmakeDecoder');
const words = readFileSync(new URL('engine/words.txt', root), 'utf8').trim();
const {groups, rows} = load('counts.json');
const abc = 'qwertasdfgzxcvb', xyz = 'poiuy;lkjh/.,mn';
const keys = (w, left) => [...w].map(c => {
  const i = (left ? xyz : abc).indexOf(c);
  return i === -1 ? c : (left ? abc : xyz)[i];
}).join('');
const head = new Map();
for (const [name, group] of Object.entries(groups)) {
  for (const w of group) {
    assert.equal(keys(w, false), keys(name, false));
    assert.equal(keys(w, true), keys(name, true));
    head.set(w, name);
  }
}

// Short contexts establish a prior. Each extra token needs enough
// independent observations to beat that prior before we change the word.
function compile({strength, ratio}, depth = 3) {
  const model = Object.create(null);
  for (const [name, table] of Object.entries(rows)) {
    const group = groups[name];
    const rules = Object.create(null);
    const posterior = new Map();
    const predictions = new Map();
    const prior = group.map((_,i) => i === 0 ? 1 : 0);
    for (let n = 1; n <= depth; n++) {
      for (const [prefix, counts] of Object.entries(table)) {
        const parts = prefix.split(' ');
        if (parts.length !== n) continue;
        let shorter = parts.slice(1).join(' ');
        if (n === 3 && !posterior.has(shorter)) shorter = parts[2];
        const parent = posterior.get(shorter) ?? prior;
        const fallback = predictions.get(shorter) ?? 0;
        const total = counts.reduce((a,b) => a+b, strength);
        const probs = counts.map((x,i) => (x + strength*parent[i])/total);
        posterior.set(prefix, probs);
        let win = probs.indexOf(Math.max(...probs));
        if (win !== fallback && probs[win] < ratio*probs[fallback]) win = fallback;
        predictions.set(prefix, win);
        // Store only changes. Store a default too if it cancels a shorter rule.
        if (win !== fallback) rules[prefix] = group[win];
      }
    }
    if (Object.keys(rules).length) model[name] = rules;
  }
  return model;
}
const empty = () => ({n:0,before:0,after:0,gains:0,losses:0,before4:0,after4:0});
function add(t, prev, next) {
  t.n++;
  t.before += +(prev === 1);
  t.after += +(next === 1);
  t.gains += +(prev !== 1 && next === 1);
  t.losses += +(prev === 1 && next !== 1);
  t.before4 += +(prev <= 4);
  t.after4 += +(next <= 4);
}
function rank(decoder, raw, prefix, target) {
  const result = decoder.decode(raw, prefix + ' ', false, true, true);
  const index = result.slice(2,6).findIndex(w => w.toLowerCase() === target);
  return result[1].toLowerCase() === target ? 1 : index >= 1 ? index+1 : 5;
}
const pct = (a, n) => +(100*a/n).toFixed(3);
function prepare(split, left) {
  const base = make(words, left);
  return Object.fromEntries(Object.entries(split).map(([set,items]) =>
    [set,items.map(([src,prefix,w]) => {
      assert(head.has(w) && prefix.length);
      const raw = keys(w,left);
      return [src,prefix,w,raw,rank(base,raw,prefix,w)];
    })]));
}
function score(cases, model, left) {
  const candidate = make(words, left, model);
  const report = {};
  for (const [set,items] of Object.entries(cases)) {
    const results = {all:empty(),books:empty(),morechat:empty(),sentences:empty(),chat:empty(),usual:empty(),alternative:empty()};
    const perWord = Object.fromEntries([...head.keys()].map(w => [w,empty()]));
    for (const [src, prefix, w, raw, baseline] of items) {
      const result = rank(candidate,raw,prefix,w);
      for (const metric of [results.all, results[src], results[head.get(w) === w ? 'usual':'alternative'],perWord[w]])
        add(metric, baseline, result);
    }
    const present = Object.values(perWord).filter(m => m.n);
    results.words = present.length;
    results.macro = ['before','after'].map(k => pct(present.reduce((s,m) => s+m[k]/m.n,0), present.length));
    if (set === 'balanced') results.perWord = perWord;
    report[set] = results;
  }
  return report;
}
function compact(report) {
  return Object.fromEntries(Object.entries(report).map(([set,r]) => {
    const {all:t} = r;
    return [set, [t.n,pct(t.before,t.n),pct(t.after,t.n),t.gains,t.losses,r.macro]];
  }));
}
// Alternative selection: fewest new mistakes on the development sample,
// then most improvements, independent of any individual Practice examples.
function conservative(rows) {
  return [...rows].sort((a,b) => a.scores.random[4]-b.scores.random[4] ||
    b.scores.random[3]-a.scores.random[3])[0].config;
}
const action = process.argv[2];
if (action === 'tune') {
  const cases = prepare(load('dev.json'),false);
  const metrics = [];
  for (const strength of [2,5,12,24]) {
    for (const ratio of [1,2]) {
      const config = {strength,ratio};
      const model = compile(config);
      const report = score(cases,model,false);
      const metric = {config,bytes:Buffer.byteLength(JSON.stringify(model)),scores:compact(report)};
      metrics.push(metric);
      console.log(JSON.stringify(metric));
    }
  }
  // Predeclared selection criterion: maximize accuracy on naturally sampled
  // events, then balanced word accuracy. Never tune on test or Practice.
  metrics.sort((a,b) => b.scores.random[2]-a.scores.random[2] || b.scores.balanced[5][1]-a.scores.balanced[5][1]);
  save('dev-results.json',metrics);
  save('model.json', compile(metrics[0].config));
  save('conservative.json', compile(conservative(metrics)));
} else if (action === 'conservative' || action === 'release') {
  // Freeze the original development choice when expanding the corpus.
  const config = action === 'release' ? {strength:24,ratio:2} : conservative(load('dev-results.json'));
  const model = compile(config);
  save('conservative.json',model);
  const test = load('test.json');
  const report = {config};
  for (const left of [false,true]) {
    const hand = left ? 'left' : 'right';
    report[hand] = score(prepare(test,left),model,left);
    console.log(hand,JSON.stringify(config),JSON.stringify(compact(report[hand])));
  }
  save('conservative-results.json',report);
} else if (action === 'test') {
  const config = load('dev-results.json')[0].config;
  const test = load('test.json');
  const model = load('model.json');
  assert.equal(JSON.stringify(model),JSON.stringify(compile(config)));
  const digest = createHash('sha256').update(readFileSync(path('model.json'))).digest('hex');
  const results = {config,digest,groups,metadata:load('metadata.json')};
  for (const left of [false,true]) {
    const cases = prepare(test,left);
    const hand = left ? 'left' : 'right';
    const full = score(cases,model,left);
    const one = score(cases,compile(config,1),left);
    results[hand] = {full, one:compact(one)};
    console.log(hand,JSON.stringify({full:compact(full),one:compact(one)}));
  }
  save('results.json',results);
  const header = 'word,usual,right_keys,left_keys,attempts,baseline,context,gains,losses,baseline_top4,context_top4';
  const lines = [header];
  for (const [w,name] of head) {
    const m = results.right.full.balanced.perWord[w];
    lines.push([w,name,keys(w,false),keys(w,true),...Object.values(m)].map(x => '"'+x+'"').join(','));
  }
  writeFileSync(path('words.csv'),lines.join('\n')+'\n');
} else {
  throw Error('Use tune, test, release or conservative');
}
