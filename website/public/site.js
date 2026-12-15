// The Mail window on the home page, plus copy buttons and the screenshot tabs.
(() => {
  const list = document.querySelector('.mac .list');
  if (!list) return;
  const junkBox = document.querySelector('.side .junk');
  const junkCount = junkBox.querySelector('b');
  const inboxCount = document.querySelector('.side .inbox b');
  const calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
  let junk = 0;
  let kept = 0;
  let timers = [];

  const later = (fn, ms) => { timers.push(setTimeout(fn, ms)); };
  const counts = () => { junkCount.textContent = junk; inboxCount.textContent = kept; };

  // One message arrives, is checked, then stays or leaves for Junk.
  function deliver(row, done) {
    const tag = row.querySelector('.tag');
    const verdict = tag.dataset.verdict;
    const isJunk = row.dataset.kind === 'junk';
    if (calm) {
      row.classList.add('show');
      tag.textContent = verdict;
      if (isJunk) junk += 1; else kept += 1;
      counts();
      if (done) done();
      return;
    }
    tag.textContent = 'Checking';
    row.classList.remove('gone');
    row.classList.add('show', 'checking');
    later(() => {
      row.classList.remove('checking');
      tag.textContent = verdict;
      if (!isJunk) {
        kept += 1;
        counts();
        if (done) later(done, 450);
        return;
      }
      later(() => {
        row.classList.add('gone');
        row.addEventListener('animationend', () => {
          row.classList.remove('show', 'gone');
          junk += 1;
          counts();
          junkBox.classList.add('bump');
          later(() => junkBox.classList.remove('bump'), 500);
          if (done) done();
        }, { once: true });
      }, 1500);
    }, 950);
  }

  function play() {
    timers.forEach(clearTimeout);
    timers = [];
    junk = 0;
    kept = 0;
    counts();
    const rows = [...list.querySelectorAll('.msg:not(.extra)')];
    list.querySelectorAll('.msg').forEach((row) => row.classList.remove('show', 'gone', 'checking'));
    let i = 0;
    const next = () => { if (i < rows.length) deliver(rows[i++], () => later(next, 250)); };
    later(next, 500);
  }

  document.querySelectorAll('[data-send]').forEach((button) => button.addEventListener('click', () => {
    const row = list.querySelector('.msg.extra[data-sample="' + button.dataset.send + '"]');
    if (!row || row.classList.contains('show')) return;
    list.prepend(row);
    deliver(row);
  }));
  const replay = document.querySelector('[data-replay]');
  if (replay) replay.addEventListener('click', play);
  play();
})();

document.querySelectorAll('[data-copy]').forEach((button) => {
  button.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(button.dataset.copy);
      const label = button.textContent;
      button.textContent = 'Copied';
      setTimeout(() => { button.textContent = label; }, 1400);
    } catch (_) { /* clipboard not allowed; the text can still be selected */ }
  });
});

document.querySelectorAll('.showcase').forEach((showcase) => {
  const tabs = showcase.querySelectorAll('[role="tab"]');
  tabs.forEach((tab) => tab.addEventListener('click', () => {
    tabs.forEach((other) => other.setAttribute('aria-selected', String(other === tab)));
    showcase.querySelectorAll('.frame img').forEach((image) => { image.hidden = image.dataset.name !== tab.dataset.shot; });
  }));
});

// The visitor count in the footer, from the counter at visits.apoorvdarshan.com. A browser is counted at most once a
// day and only on the deployed site; until a count arrives, or if it never does, the line stays empty.
(() => {
  const box = document.querySelector('footer.site .visits');
  if (!box || location.protocol !== 'https:' || /^(localhost|127\.|\[::1\])/.test(location.hostname)) return;
  const today = new Date().toISOString().slice(0, 10);
  let counted;
  try {
    counted = localStorage.getItem('visit-day') === today;
  } catch (_) {
    counted = true; // storage is blocked: only read the count, so this browser can't inflate it
  }
  const url = 'https://visits.apoorvdarshan.com/v1/coincide';
  fetch(url, { method: counted ? 'GET' : 'POST', headers: { Accept: 'application/json' } })
    .then((response) => (response.ok ? response.json() : null))
    .then((data) => {
      if (!data || typeof data.visits !== 'number' || !(data.visits > 0)) return;
      try { localStorage.setItem('visit-day', today); } catch (_) { /* the count still shows */ }
      box.textContent = new Intl.NumberFormat('en-US').format(data.visits) + (data.visits === 1 ? ' visitor' : ' visitors');
      box.classList.add('shown');
    })
    .catch(() => {});
})();
