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

test('short openers need strong exact frequency evidence on either hand', () => {
  for (const [decoder, keys] of [[right, 'ko'], [right, 'oi'], [left, 'dw'], [left, 'tw']])
    assert.equal(decoder.shortOpening(keys), true, keys);
  for (const text of ['hi', 'ok', 'no', 'you', 'i', 'KO', 'ko.', 'look'])
    assert.equal(right.shortOpening(text), false, text);
  const personal = makeDecoder(words);
  personal.setWords('Ko');
  assert.equal(personal.shortOpening('ko'), false);
});

test('offline collision rules are optional, longest first, and restricted to exact readings', () => {
  const model = { model: { just: 'modes', 'it just': 'model', 'call it just': 'modes', wrong: 'unrelated' } };
  for (const [isLeft, keys] of [[false, 'mokil'], [true, 'vwdes']]) {
    const trial = makeDecoder(words, isLeft, model);
    const standard = isLeft ? left : right;
    assert.equal(accept(standard, keys, 'just '), 'model');
    assert.equal(accept(trial, keys, 'just '), 'modes');
    assert.equal(accept(trial, keys, 'it just '), 'model');
    assert.equal(accept(trial, keys, 'please call it just '), 'modes');
    assert.equal(accept(trial, keys, 'wrong '), 'model');
    for (const [normal, oneHand] of [[true, true],[false,false]]) {
      assert.deepEqual(Array.from(trial.decode(keys,'just ',normal,oneHand,true)),
        Array.from(standard.decode(keys,'just ',normal,oneHand,true)));
    }
    const result = trial.decode(keys, 'just ', false, true, true);
    for (const word of ['model', 'modes', keys]) assert.ok(result.slice(2).includes(word));
    trial.setWords('just model');
    assert.equal(accept(trial, keys, 'just '), 'model');
    trial.setWords('model');
    assert.equal(accept(trial, keys, 'call it just '), 'model');
  }
});

test('both hands can enter hello world', () => {
  assert.equal(accept(right, 'hillo'), 'hello');
  assert.equal(accept(left, 'gessw'), 'hello');
  assert.equal(accept(right, 'ooulk', 'hello '), 'world');
  assert.equal(accept(left, 'wwrsd', 'hello '), 'world');
});

test('context disambiguates the same five keys', () => {
  assert.equal(accept(right, 'ooulk', 'I '), 'would');
  assert.equal(accept(left, 'wwrsd', 'I '), 'would');
  assert.equal(accept(right, 'ooulk', 'hello '), 'world');
});

test('adaptive shows common competing endings even with a confident default', () => {
  for (const [decoder, keys] of [[right, 'mokil'], [left, 'vwdes']]) {
    const result = decoder.decode(keys, '', false, true, true);
    assert.deepEqual(Array.from(result.slice(2, 4)), ['model', 'modes']);
    assert.notEqual(decoder.confidence(keys, result[1], result.slice(2), false), 2);
    assert.equal(accept(decoder, keys, 'we need a different '), 'model');
    assert.equal(accept(decoder, keys, 'we need two different '), 'modes');
    assert.equal(accept(decoder, keys, 'different '), 'model');
  }
});

test('count matching two and three word contexts separately from more common short matches', () => {
  const decoder = makeDecoder(words);
  const lines = [
    ...Array(12).fill('my word'), 'check my word', ...Array(3).fill('check my work'),
    'please check my word', 'please check my work', 'please check my word',
  ];
  for (const examples of [lines, [...lines].reverse()]) {
    decoder.setWords(examples.join('\n'));
    assert.equal(accept(decoder, 'oouk', 'my '), 'word');
    assert.equal(accept(decoder, 'oouk', 'check my '), 'work');
    assert.equal(accept(decoder, 'oouk', 'can you please check my '), 'word');
    assert.equal(accept(decoder, 'oouk', 'PLEASE CHECK MY '), 'word');
  }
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

test('a neighboring key shared by spelling variants still resolves on Space', () => {
  const result = right.decode('opyimi.inh', 'can we do some more ', false, true, true);
  assert.deepEqual(Array.from(result), ['optimizing', 'optimizing', 'optimizing', 'opyimi.inh', 'optimising']);
  assert.equal(accept(right, 'Opyimi.inh'), 'Optimizing');
  assert.equal(accept(right, 'opyimilinh'), 'optimising');
  assert.equal(accept(right, 'opyimi/inh'), 'optimizing');
  assert.equal(accept(right, 'opyimi;inh'), 'optimising');
});

test('personal examples break ties in context without replacing other readings', () => {
  for (const [isLeft, keys] of [[false, 'liyl'], [true, 'sets']]) {
    const decoder = makeDecoder(words, isLeft);
    const original = accept(decoder, keys);
    decoder.setWords('lets go\nokay lets\ntwo sets');
    assert.equal(accept(decoder, keys), 'lets');
    assert.equal(accept(decoder, keys, 'okay '), 'lets');
    assert.equal(accept(decoder, keys, 'two '), 'sets');
    assert.equal(accept(decoder, keys, 'the family '), original);
    assert.ok(decoder.decode(keys, '', false, true, true).slice(2).includes('sets'));
    decoder.setWords('lets go\nsets of');
    assert.equal(accept(decoder, keys), original);
    decoder.setWords('sets\nlets go');
    assert.equal(accept(decoder, keys), 'sets');
    decoder.setWords('');
    assert.equal(accept(decoder, keys), original);
  }
});

test('an unrelated third rival keeps a spelling repair uncertain', () => {
  const result = right.decode('lih;li.i', '', false, true, true);
  assert.equal(result[1], 'lih;li.i');
  for (const word of ['legalize', 'legalise', 'legalese']) assert.ok(result.slice(2).includes(word));
});

test('missing apostrophes in negative contractions keep literal alternatives', () => {
  for (const [decoder, keys] of [[right, 'koilny'], [left, 'dwesbt']]) {
    const result = decoder.decode(keys, '', false, true, true);
    assert.equal(result[1], "doesn't");
    assert.ok(result.slice(2).includes('doesnt'));
    assert.ok(result.slice(2).includes(keys));
  }
  const custom = makeDecoder(words);
  custom.setWords('doesnt');
  assert.equal(accept(custom, 'koilny'), 'doesnt');
});

test('bundled rules only select exact dictionary readings on both hands', () => {
  const model = JSON.parse(resource('context.json'));
  const known = new Set(words.split(' ').slice(0, 10000));
  const rightKeys = 'yuiophjkl;nm,./', leftKeys = 'trewqgfdsabvcxz';
  for (const [src, dst] of [[leftKeys, rightKeys], [rightKeys, leftKeys]]) {
    const fold = w => Array.from(w, ch => dst[src.indexOf(ch)] ?? ch).join('');
    let count = 0;
    for (const [head, rules] of Object.entries(model)) {
      assert.ok(known.has(head));
      for (const [prefix, winner] of Object.entries(rules)) {
        assert.ok(prefix.split(' ').length <= 3);
        assert.ok(known.has(winner));
        assert.equal(fold(head), fold(winner));
        count++;
      }
    }
    assert.equal(count, 4596);
  }
});

test('Free typing preferences can override the base, then revert without training it', () => {
  const model = JSON.parse(resource('context.json'));
  for (const [leftHand, key] of [[false, 'liyl'], [true, 'sets']]) {
    const d = makeDecoder(words, leftHand, model);
    const id = d.voteID('ok ', key, 'sets');
    const other = d.voteID('ok ', key, 'lets');
    assert.match(id, /^v1\.\d+\.\d+$/);
    assert.equal(d.voteID('unknownzzzz ', key, 'sets'), '');
    assert.equal(d.voteID('ok ', 'xyz', 'sets'), '');
    const pick = () => accept(d, key, 'ok ');
    assert.equal(pick(), 'lets');
    d.setPractice({}, {}, false, { [id]: 2 });
    assert.equal(pick(), 'lets');
    d.setPractice({}, {}, false, { [id]: 3 });
    assert.equal(pick(), 'sets');
    assert.ok(d.continuations('ok ').includes('sets'));
    assert.ok(!d.continuations('hello ').includes('sets'));
    assert.equal(accept(d, key, 'and '), 'lets');
    d.setPractice({}, {}, false, { [id]: 3, [other]: 3 });
    assert.ok(!d.continuations('ok ').includes('sets'));
    assert.equal(pick(), 'lets');
    d.setPractice({}, {}, false, { [id]: 4, [other]: 3 });
    assert.equal(pick(), 'sets');
    d.setWords('ok lets');
    assert.equal(d.continuations('ok ')[0], 'lets');
    assert.equal(pick(), 'lets');
    d.setWords('');
    d.setPractice({}, {});
    assert.equal(pick(), 'lets');
  }
});

test('Adaptive can display a rival even with high confidence in the same default', () => {
  const options = ['would', 'world', 'ooulk'];
  assert.equal(right.confidence('ooulk', 'would', options, true), 2);
  assert.equal(right.confidence('ooulk', 'would', options, true, true), 1);
  assert.equal(right.confidence('hillo', 'hello', ['hello','hillo'], true, true), 2);
});

test('dictionary recovery only fills a unique interior gap and protects personal words', () => {
  for (const [decoder, keys] of [[right, 'lomoni'], [left, 'swvwbe']]) {
    const original = accept(decoder, keys);
    assert.equal(decoder.dictionaryRecovery(keys, original), 'someone');
    assert.equal(accept(decoder, keys), original);
    assert.equal(decoder.dictionaryRecovery(keys, 'the'), null);
  }
  assert.equal(right.dictionaryRecovery('minuil', 'venues'), 'minutes');
  for (const key of ['moi', 'hillo', 'lomoni.', 'lomon', 'LOMONI', 'ui;kin']) {
    assert.equal(right.dictionaryRecovery(key, key), null);
  }
  const custom = makeDecoder(words);
  custom.setWords('Somone');
  assert.equal(custom.dictionaryRecovery('lomoni', 'Somone'), null);
  assert.equal(makeDecoder('flight').dictionaryRecovery('jihhy', 'jihhy'), 'flight');
  assert.equal(makeDecoder('flight fright').dictionaryRecovery('jihhy', 'jihhy'), null);
  assert.equal(makeDecoder('flight').dictionaryRecovery('jlihh', 'jlihh'), null);
  assert.equal(makeDecoder('letter').dictionaryRecovery('liyiu', 'liyiu'), null);
});

test('contractions follow exact readings on either hand and preserve real-word collisions', () => {
  for (const [d, side, other] of [[right,'poiuy;lkjh/.,mn','qwertasdfgzxcvb'], [left,'qwertasdfgzxcvb','poiuy;lkjh/.,mn']]) {
    const keys = w => Array.from(w, c => side[other.indexOf(c)] || c).join('');
    for (const word of ["you're", "you'll", "we've", "they've", "they're", "should've", "that's", "what's"]) {
      const plain = word.replace("'", '');
      const raw = keys(plain);
      const result = d.decode(raw,'',false,true,true);
      assert.equal(result[1], word);
      assert.ok(result.slice(2).includes(plain));
      assert.ok(result.slice(2).includes(raw));
      assert.ok(!d.decode(raw,'',true,false,true)[1].includes("'"));
    }
    for (const word of ['its','were','lets','well','cant','wont','ill','shell','wed','his','eve','york']) {
      assert.ok(!accept(d, keys(word)).includes("'"), word);
    }
  }
  const custom = makeDecoder(words);
  custom.setWords('youre');
  assert.equal(accept(custom,'youui'), 'youre');
});

test('the shipped decoder has word repair but no sentence review', () => {
  assert.equal(right.reviewOptions, undefined);
  assert.equal(right.reviewMirrors, undefined);
  assert.equal(right.transposedReading('ypyinh', ['typing', 'toying']), 'typing');
  assert.equal(right.restoredPair('yhoulh'), 'though');
});

const makeLegacyDecoder = runInNewContext(resource('engine.js') + '\n' + resource('../tools/legacy-review.js') + '\nmakeDecoder');
const legacyLeft = makeLegacyDecoder(words, true);

test('sentence review shortlists use folded proximity and leave dictionary entries alone', () => {
  const d = makeLegacyDecoder(words);
  assert.deepEqual(Array.from(d.reviewOptions(';;llo')), ['also']);
  assert.equal(d.reviewOptions('onno;uk')[0], 'onboard');
  for (const decoder of [d, legacyLeft]) {
    assert.equal(decoder.reviewOptions('keybaord')[0], 'keyboard');
    assert.equal(decoder.reviewOptions('tomorow')[0], 'tomorrow');
    assert.equal(decoder.reviewOptions('keyboard').length, 0);
    assert.equal(decoder.reviewOptions('app123').length, 0);
    assert.equal(decoder.reviewRule('teh'), 'the');
    assert.equal(decoder.reviewRule('sucess'), 'success');
    assert.ok(decoder.reviewOptions('hillo').length <= 4);
  }
  d.setWords('teh\nkeybaord\nsucess');
  assert.equal(d.reviewRule('sucess'), undefined);
  assert.equal(d.reviewRule('teh'), undefined);
  assert.equal(d.reviewOptions('keybaord').length, 0);
});

test('folded negative contractions need a nearby subject and respect saved spellings', () => {
  const d = makeLegacyDecoder(words);
  assert.equal(d.reviewNegative('kiouny', 'No it still '), "doesn't");
  for (const prefix of ['', 'I saw ', 'they still ']) {
    assert.equal(d.reviewNegative('kiouny', prefix), undefined);
  }
  d.setWords('kiouny');
  assert.equal(d.reviewNegative('kiouny', 'it still '), undefined);
});

test('Strong repairs a dominant repeated physical key on either hand', () => {
  const d = makeLegacyDecoder(words);
  assert.equal(d.restoredPair('yhoulh'), 'though');
  assert.equal(left.restoredPair('tgwrsg'), 'though');
  assert.deepEqual(Array.from(d.reviewOptions('yhoulh', '', true, true)), ['though']);
  assert.equal(d.reviewOptions('yhoulh', '', true, false).length, 0);
  for (const key of ['yhouhh', 'ypyinh', 'h;ninh', 'yhouly']) assert.equal(d.restoredPair(key), '');
  d.setWords('yhoulh');
  assert.equal(d.restoredPair('yhoulh'), '');
});

test('only Strong sentence review considers plausible slips in real words', () => {
  for (const isLeft of [false, true]) {
    const d = makeLegacyDecoder(words, isLeft);
    const options = (word, prefix = '') => Array.from(d.reviewOptions(word, prefix, true));
    assert.equal(d.reviewOptions('leaning').length, 0);
    assert.ok(options('leaning').includes('leaving'));
    assert.ok(options('writin').includes('writing'));
    assert.ok(!options('leaning').includes('leading'), 'distant key substitution');
    assert.deepEqual(options('works'), [], 'common word');
    assert.deepEqual(options('our'), [], 'short word');
    assert.ok(options('leaning').length <= 3);
    d.setWords('we are leaning');
    assert.deepEqual(options('leaning', 'we are '), [], 'personal phrase');
    d.setWords('leaning');
    assert.deepEqual(options('leaning'), [], 'personal spelling');
  }
});

test('Strong can compare exact common mirror readings without changing the space default', () => {
  for (const isLeft of [false, true]) {
    const d = makeLegacyDecoder(words, isLeft);
    const keys = isLeft ? 'sets' : 'liyl';
    const before = accept(d, keys);
    assert.deepEqual(Array.from(d.reviewMirrors('sets')), ['sets', 'lets', 'sits']);
    assert.deepEqual(Array.from(d.reviewMirrors('works')), ['works', 'words']);
    assert.equal(d.reviewMirrors('sets', 'the sun ').length, 0);
    assert.equal(d.reviewMirrors('let').length, 0);
    assert.equal(accept(d, keys), before);
    d.setWords('custom sets\nsets of');
    assert.equal(d.reviewMirrors('sets', 'custom ').length, 0);
    assert.equal(d.reviewMirrors('sets', '', 'of').length, 0);
    d.setWords('Sets');
    assert.equal(d.reviewMirrors('sets').length, 0);
  }
});

test('Strong recovers a displaced key without changing the ordinary decoder', () => {
  const d = makeLegacyDecoder(words);
  const original = accept(d, 'li;ii');
  const options = word => Array.from(d.reviewOptions(word, '', true, true));
  assert.deepEqual(options('li;ii'), ['leave']);
  assert.deepEqual(options('ni,uuli'), ['because']);
  assert.ok(!d.reviewOptions('li;ii', '', true, false).includes('leave'));
  assert.equal(accept(d, 'li;ii'), original);
  assert.ok(!options('mangle').includes('angle'));
  assert.equal(d.droppedG('lookin'), true);
  for (const word of ['certain', 'cousin', 'begin', 'margin', 'protein']) assert.equal(d.droppedG(word), false);
  d.setWords('lookin\nleave');
  assert.equal(d.droppedG('lookin'), false);
  assert.ok(!options('li;ii').includes('leave'));
});

test('sentence fragments require supported keys, a dictionary match and no saved override', () => {
  const d = makeLegacyDecoder(words);
  assert.equal(d.reviewFragment('recommend;tions', '')[0], 'recommendations');
  assert.equal(d.reviewFragment('optimi.inh', '')[0], 'optimizing');
  assert.equal(d.reviewFragment('analy.i', '')[0], 'analyze');
  for (const token of ['word,word', 'example.com', 'host.io', 'foo/bar', 'name@site', 'v1.2', 'a.b.c']) {
    assert.equal(d.reviewFragment(token, '').length, 0);
  }
  assert.equal(d.transposedReading('ypyinh', ['typing','toying']), 'typing');
  assert.equal(d.transposedReading('ypyinh', ['toying','typing']), '');
  d.setWords('recommendations');
  assert.equal(d.reviewFragment('recommend;tions', '').length, 0);
  assert.equal(legacyLeft.reviewFragment('recommend;tions', '').length, 0);
});
