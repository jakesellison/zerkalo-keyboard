import { test } from 'node:test';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import assert from 'node:assert/strict';

// Load the same script JavaScriptCore runs, with no personal files or Node globals.
const resource = (name) => readFileSync(new URL('../engine/' + name, import.meta.url), 'utf8');
const makeDecoder = runInNewContext(resource('engine.js') + '\nmakeDecoder');
const words = resource('words.txt').trim();
const right = makeDecoder(words);
const left = makeDecoder(words, true);
const accept = (decoder, keys, context = '') => decoder.decode(keys, context, false, true, true)[1];

test('both hands can enter hello world', () => {
  assert.equal(accept(right, 'hillo'), 'hello');
  assert.equal(accept(left, 'gessw'), 'hello');
  assert.equal(accept(right, 'ooulk', 'hello '), 'world');
  assert.equal(accept(left, 'wwrsd', 'hello '), 'world');
});

test('context disambiguates the same five keys', () => {
  assert.equal(accept(right, 'ooulk', 'I '), 'would');
  assert.equal(accept(right, 'ooulk', 'hello '), 'world');
});

test('corrections keep the original keys available', () => {
  for (const [keys, word] of [['puikijy', 'predict'], ['jun,yion;liy', 'functionality']]) {
    const result = right.decode(keys, '', false, true, true);
    assert.equal(result[1], word);
    assert.ok(result.slice(2).includes(keys));
  }
});

test('a personal word belongs only to its decoder and can be cleared', () => {
  const personal = makeDecoder(words);
  const keys = '/iuk;lo';
  const initial = accept(right, keys);
  personal.setWords('Zerkalo');
  assert.equal(accept(personal, keys), 'Zerkalo');
  assert.equal(accept(right, keys), initial);
  personal.setWords('');
  assert.equal(accept(personal, keys), initial);
});
