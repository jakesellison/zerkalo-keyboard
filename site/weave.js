// Each key has one mirrored face, one ribbon and one output letter.
function wordMap(input, output) {
  const root = document.getElementById('weave');
  const svg = document.getElementById('threads');
  const source = document.getElementById('strokes');
  const result = document.getElementById('reading');
  const ns = 'http://www.w3.org/2000/svg';
  const letters = [];
  let current = -1;
  function glyph(parent, c, x) {
    const span = document.createElement('span');
    span.textContent = c;
    span.style.left = x / 10 + '%';
    parent.append(span);
    return span;
  }
  function strand(x, y, i) {
    const group = document.createElementNS(ns, 'g');
    const d = (x - 500) / 460;
    for (let k = 0; k < 23; k++) {
      const t = k / 22 - 0.5;
      const mid = 500 + 95 * d + 145 * t * Math.sin(i * 0.65 + 0.5);
      const height = 95 + 14 * Math.sin(i * 3.5);
      const path = document.createElementNS(ns, 'path');
      path.setAttribute('pathLength', '1');
      group.append(path);
      path.setAttribute(
        'd',
        'M' +
          (x + 6 * t) +
          ' 0 C ' +
          (x + t * 29) +
          ' ' +
          (74 + t * 61) +
          ' ' +
          (mid - 40 * Math.sin(i * 2.1)) +
          ' ' +
          (height - 46) +
          ' ' +
          mid +
          ' ' +
          height +
          ' S ' +
          (y - t * 24) +
          ' ' +
          (115 + t * 55) +
          ' ' +
          (y - 5 * t) +
          ' 190',
      );
    }
    svg.append(group);
    return group;
  }
  const n = input.length;
  const pitch = Math.min(110, 900 / (input.length - 1));
  for (let i = 0; i < n; i++) {
    if (input[i] === ' ') continue;
    const x = 500 + (i - (input.length - 1) / 2) * pitch;
    const y = 500 + (i - (n - 1) / 2) * 53;
    const a = glyph(source, input[i], x);
    if (right.includes(input[i])) {
      const front = document.createElement('i');
      front.textContent = input[i];
      a.replaceChildren(front);
      a.dataset.mirror = left[right.indexOf(input[i])];
    }
    const b = glyph(result, output[i], y);
    const thread = strand(x, y, i);
    if (a.dataset.mirror) {
      // Alternate between the two words. All three animations share a clock.
      const step = i < 5 ? 2 * i : 2 * (i - 6) + 1;
      const pulse = document.createElementNS(ns, 'use');
      thread.id = 'ribbon-' + i;
      pulse.setAttribute('href', '#' + thread.id);
      pulse.classList.add('pulse');
      svg.append(pulse);
      for (const node of [a, pulse, b]) node.style.setProperty('--delay', 0.72 + step * 0.41 + 's');
      b.classList.add('arrival');
    }
    if (input[i] !== output[i]) a.classList.add('fold');
    letters.push({ x, y, a, b, thread, key: i });
  }
  new IntersectionObserver(([entry]) => root.classList.toggle('away', !entry.isIntersecting)).observe(root);
  root.onclick = () =>
    root.setAttribute('aria-pressed', String(root.getAttribute('aria-pressed') !== 'true'));
  function highlight(index) {
    if (current === index) return;
    current = index;
    root.classList.toggle('tracing', index !== -1);
    for (const { a, b, thread, key } of letters) {
      for (const node of [a, b, thread]) node.classList.toggle('lit', key === index);
    }
  }
  root.onpointermove = (e) => {
    if (!letters.length) return;
    if (e.pointerType === 'touch') return;
    if (
      e.clientY > source.getBoundingClientRect().bottom + 14 &&
      e.clientY < result.getBoundingClientRect().top - 14
    )
      return highlight(-1);
    const box = root.getBoundingClientRect(),
      pos = ((e.clientX - box.left) * 1000) / box.width;
    const side = e.clientY - box.top < box.height * 0.45 ? 'x' : 'y';
    const nearest = letters.reduce((prev, c) =>
      Math.abs(c[side] - pos) < Math.abs(prev[side] - pos) ? c : prev,
    );
    highlight(Math.abs(nearest[side] - pos) < (side === 'x' ? 48 : 30) ? nearest.key : -1);
  };
  root.onpointerleave = () => highlight(-1);
}
wordMap('hillo ooulk', 'hello ' + matches.hello);
