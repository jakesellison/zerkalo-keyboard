// Supplemental checks for sparse vocabulary. Never enter the scored corpus.
import {readFileSync, writeFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
import assert from 'node:assert/strict';
const root = new URL('../../',import.meta.url);
const read = name => readFileSync(new URL(name,root),'utf8');
const data = name => JSON.parse(read('build/context/'+name+'.json'));
const make = runInNewContext(read('engine/engine.js')+'\nmakeDecoder');
const words = read('engine/words.txt').trim();
const {groups,right} = data('results');
const alternatives = {
  clarke:'the book was written by arthur c clarke',
  devon:'we spent the weekend in devon',
  ira:'he opened a retirement account called an ira',
  jin:'the last person to arrive was jin',
  jill:'jack went up the hill with jill',
  hart:'the closing act was kevin hart',
  nhl:'he played hockey in the nhl',
  reid:'the team is coached by andy reid',
  riley:'i saved the last seat for riley',
  megan:'can you send the invitation to megan',
  oils:'she paints landscapes in oils',
};
const out = {};
for (const [hand,first,second] of [['right','qwertasdfgzxcvb','poiuy;lkjh/.,mn'],['left','poiuy;lkjh/.,mn','qwertasdfgzxcvb']]) {
  const engines = [null,data('conservative'),data('model')].map(t => make(words,hand==='left',t));
  for (const word of Object.values(groups).flat()) {
    if (right.full.balanced.perWord[word].n) continue;
    // A later corpus snapshot may leave a different set uncovered.
    const text = alternatives[word] ?? 'the word i am looking for is ' + word;
    assert.ok(text.endsWith(' ' + word));
    const raw = [...word].map(c => second[first.indexOf(c)] ?? c).join('');
    const prefix = text.slice(0,-word.length);
    out[word] ??= {text};
    out[word][hand] = engines.map(engine => engine.decode(raw,prefix,false,true,true)[1]);
  }
}
writeFileSync(new URL('build/context/supplement.json',root),JSON.stringify(out,null,2)+'\n');
console.log(right.full.balanced.words,'words in public test,',Object.keys(out).length,'additional authored probes on both hands');
