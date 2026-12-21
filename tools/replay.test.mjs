import { test } from 'node:test';
import assert from 'node:assert/strict';
import { evaluate, lexicon, propose, train } from './replay.mjs';

const dictionary = lexicon(['best', 'next', 'exact', 'box', 'move', 'voce', 'city', 'mice', 'text']);
const attempt = { target: 'box', raw: 'no,' };
const early = [1, 2].map((n) => ({ time: '2026-01-0' + n + 'T00:00:00Z', trials: [attempt] }));
const profile = train(early);
const read = (raw, guess = raw) => propose({ raw, guess }, profile, dictionary);

test('repeats in one exercise and unaligned strings cannot activate a rule', () => {
  const once = train([{ ...early[0], trials: [attempt, attempt, { target: 'box', raw: 'n,' }] }]);
  assert.equal(once.aligned, 2);
  assert.deepEqual(once.rules, []);
  assert.equal(train(early.map((s) => ({ ...s, trials: [{ ...attempt, offHandKeys: 1 }] }))).aligned, 0);
});
test('the learned key transfers to different words without replacing actual words', () => {
  assert.equal(read('ni,y'), 'next');
  assert.equal(read('i,;,y'), 'exact');
  assert.equal(read('ni,y', 'best'), 'best');
  assert.equal(read('no,'), 'no,');
  assert.equal(read('ni,y.'), 'ni,y.');
  assert.equal(read('Ni,y'), 'Ni,y');
  assert.equal(read('ni.y'), 'ni.y');
  assert.equal(read('ni,y', 'Neo'), 'Neo');
  assert.equal(read(',iyy', 'city'), 'city');
  assert.equal(read('yi,y', 'text'), 'text');
  assert.equal(
    propose({ raw: 'mo,i', guess: 'mo,i' }, { rules: [{ letter: 'v', key: ',', weight: 0.8 }] }, dictionary),
    'mo,i',
  );
});
test('evaluation uses the initial commit, keeps escapes, and never sees targets when guessing', () => {
  const t = {
    target: 'next',
    raw: 'ni.y',
    guess: 'ni,y',
    chosen: 'next',
    steps: [
      { key: 'Space', raw: 'ni,y' },
      { key: 'Space', raw: 'ni.y' },
    ],
  };
  const later = [
    {
      time: '2026-01-03T00:00:00Z',
      trials: [t, { ...t, target: 'best' }, { ...t, steps: [{ key: 'Esc', raw: 'ni,y' }] }],
    },
  ];
  const result = evaluate(later, profile, dictionary);
  assert.equal(result.score.personal.rescued, 1);
  assert.equal(result.score.personal.changes, 2);
  assert.equal(result.changes[1].personal, 'next');
  assert.throws(() => evaluate(early, profile, dictionary), /overlaps/);
});
