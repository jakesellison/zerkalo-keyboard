// One reversible timeline for scroll and the context comparison.
function keyboardStory() {
  const section = el('how'),
    stage = section.querySelector('.story'),
    diagram = section.querySelector('.diagram');
  const layout = el('layout'),
    tracks = el('tracks');
  const articles = [...section.querySelectorAll('article')];
  const reduced = matchMedia('(prefers-reduced-motion: reduce)');
  const sequence = 'ooulk',
    keycaps = new Map();
  const starts = [0, 0.085, 0.305, 0.6],
    stops = [0, 0.285, 0.565, 0.99];
  const clamp = (x) => Math.max(0, Math.min(1, x));
  const ease = (x) => {
    x = clamp(x);
    return x * x * (3 - 2 * x);
  };
  let context = 'hello',
    step = -1,
    frame = 0,
    geometry,
    lastProgress,
    lastTime;
  function add(parent, tag, content = '') {
    const node = document.createElement(tag);
    node.textContent = content;
    parent.append(node);
    return node;
  }
  // Standard ANSI keyboard. Measure the actual key centers after each resize.
  for (const keys of [
    ['\x60', ...'1234567890-=', ['delete', 2]],
    [['tab', 1.5], ...'qwertyuiop[]', ['\\', 1.5]],
    [['caps lock', 1.75], ..."asdfghjkl;'", ['return', 2.25]],
    [['shift', 2.25], ...'zxcvbnm,./', ['shift', 2.75]],
    ['fn', '⌃', '⌥', ['⌘', 1.25], [' ', 5.5], ['⌘', 1.25], '⌥', '←', '↕', '→'],
  ]) {
    const row = add(layout, 'div');
    for (const item of keys) {
      const [label, units] = Array.isArray(item) ? item : [item, 1];
      const slot = add(row, 'div'),
        cap = add(slot, 'span', label);
      slot.style.flex = units;
      if (label.length > 1) cap.className = 'modifier';
      keycaps.set(label, cap);
    }
  }
  const pairs = Array.from(sequence, (key, i) => {
    const twin = left[right.indexOf(key)],
      column = add(tracks, 'div');
    const faces = [key, twin].map((letter) => ({
      letter,
      cap: keycaps.get(letter),
      node: add(column, 'span', letter),
    }));
    return { column, faces, at: [0.09, 0.19, 0.31, 0.39, 0.47][i] };
  });
  const meter = el('progress');
  const contexts = section.querySelectorAll('[data-context]');
  function resolve() {
    const word = matches[context];
    el('prefix').textContent = context;
    el('match').textContent = context + ' ' + word;
    for (const b of contexts) b.setAttribute('aria-pressed', String(b.dataset.context === context));
    for (const [i, pair] of pairs.entries()) {
      const chosen = pair.faces.findIndex((f) => f.letter === word[i]);
      pair.faces.forEach((f, j) => f.node.classList.toggle('picked', chosen === j));
    }
    tracks.classList.toggle('short', context === 'I');
  }
  for (const b of contexts)
    b.onclick = () => {
      tracks.classList.add('swapping');
      context = b.dataset.context;
      resolve();
      if (lastProgress < 0.955) move(3);
    };
  resolve();
  function measure() {
    const box = diagram.getBoundingClientRect(),
      row = tracks.getBoundingClientRect();
    const point = (cap) => {
      const r = cap.getBoundingClientRect();
      return { x: r.left + r.width / 2 - box.left, y: r.top + r.height / 2 - box.top };
    };
    for (const { faces } of pairs) for (const f of faces) f.from = point(f.cap);
    geometry = {
      width: box.width,
      center: row.top + row.height / 2 - box.top,
      pitch: parseFloat(getComputedStyle(tracks).fontSize),
    };
  }
  function draw(time = performance.now()) {
    frame = 0;
    const distance = section.offsetHeight - stage.offsetHeight;
    const top = section.getBoundingClientRect().top;
    const target = clamp(-top / Math.max(1, distance));
    meter.style.setProperty('--fill', target);
    meter.setAttribute('aria-valuenow', Math.round(target * 100));
    meter.classList.toggle('pinned', top <= 0);
    if (geometry && lastProgress === target) return;
    // Smooth individual wheel ticks without capturing scroll or snapping the page.
    let progress = target;
    if (!reduced.matches && geometry && top < 0 && top > -distance) {
      const elapsed = Math.min(40, Math.max(1, time - lastTime));
      const delta = target - lastProgress;
      if (Math.abs(delta) > 0.0002) {
        progress = lastProgress + delta * (1 - Math.exp(-elapsed / 67));
        schedule();
      }
    }
    lastTime = time;
    lastProgress = progress;
    const index = starts.findLastIndex((start) => progress >= start);
    if (index !== step) {
      step = index;
      stage.dataset.step = step;
      articles.forEach((article, i) => {
        article.inert = i !== step;
        article.setAttribute('aria-hidden', String(i !== step));
      });
    }
    if (!geometry) measure();
    const { width, center, pitch } = geometry;
    const p = reduced.matches ? stops[step] : progress;
    // Let all five pairs settle before choosing one letter in each column.
    // Only after the fifth choice lands do we tighten the spacing.
    const align = ease((p - 0.884) / 0.075);
    if (p < 0.88) tracks.classList.remove('swapping');
    tracks.style.setProperty('--align', align);
    for (const [i, { column, faces, at }] of pairs.entries()) {
      const duration = i < 2 ? 0.09 : 0.077;
      const press = clamp((p - at) / duration);
      const focus = (p < 0.09 && i === 0) || (press > 0 && press < 0.96);
      const selection = ease((p - 0.61 - i * 0.052) / 0.064);
      const x = width / 2 + (i - 2) * pitch * 1.36;
      column.style.left = x + 'px';
      column.style.setProperty('--shift', (i - 2) * -0.74 * align + 'em');
      column.style.setProperty('--select', selection);
      for (const [j, { cap, from, node }] of faces.entries()) {
        // O is pressed twice. Release between presses, even with the same pair.
        if (i !== 1 || p >= at) {
          cap.classList.toggle(j === 0 ? 'pressed-key' : 'twin-key', focus);
          cap.style.setProperty('--press', focus ? Math.sin(Math.PI * press) : 0);
        }
        const t = clamp((press - 0.105 * j) / 0.895);
        const y = center + (j === 0 ? -0.68 : 0.68) * pitch;
        const dx = (from.x - x) * (1 - ease((t - 0.12) / 0.74));
        const dy = (from.y - y) * (1 - t * t * (2.7 - 1.7 * t));
        node.style.setProperty('--x', dx + 'px');
        node.style.setProperty('--y', dy + 'px');
        node.style.setProperty('--visible', ease(t * 5));
        node.style.setProperty('--scale', 0.39 + 0.61 * ease(t));
        node.classList.toggle('falling', t > 0 && t < 0.96);
      }
    }
  }
  function move(i) {
    if (i < 0 || i >= stops.length) return;
    const top =
      scrollY + section.getBoundingClientRect().top + (section.offsetHeight - stage.offsetHeight) * stops[i];
    window.scrollTo({ top, behavior: reduced.matches ? 'instant' : 'smooth' });
  }
  function schedule() {
    if (!frame) frame = requestAnimationFrame(draw);
  }
  new ResizeObserver(() => {
    geometry = null;
    schedule();
  }).observe(stage);
  reduced.addEventListener('change', () => {
    geometry = null;
    schedule();
  });
  window.addEventListener('scroll', schedule, { passive: true });
  window.addEventListener('resize', () => {
    geometry = null;
    schedule();
  });
  draw();
}
keyboardStory();
