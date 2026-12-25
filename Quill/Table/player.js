// Keeps an open player page up to date. The page itself is finished HTML.
(() => {
  const notes = document.getElementById('notes');
  const status = document.getElementById('status');
  const path = notes.dataset.path;
  const storageKey = `quill-read:${path}`;
  let source, retry, linkEnded = false;

  const rows = () => [...notes.querySelectorAll('details')];
  const latest = () => document.getElementById('latest');

  // Read marks: which entries this browser has opened, by when they were shared.
  const readMarks = (() => {
    try { return JSON.parse(localStorage.getItem(storageKey)); } catch { return null; }
  })() ?? Object.fromEntries(rows().map(row => [row.id, row.dataset.shared]));

  function markRead(row) {
    readMarks[row.id] = row.dataset.shared;
    row.classList.remove('unread');
    remember();
  }
  function remember() {
    try { localStorage.setItem(storageKey, JSON.stringify(readMarks)); } catch { /* private browsing */ }
  }
  function showReadMarks() {
    for (const row of rows()) row.classList.toggle('unread', readMarks[row.id] !== row.dataset.shared && !row.open);
  }

  function say(text) { status.textContent = text; }
  function sayConnected() { say('Connected'); }

  // Replaces the notes without closing what is open or moving the reader.
  function show(html) {
    const open = new Set(rows().filter(row => row.open).map(row => row.id));
    const before = latest()?.dataset;
    const atTop = scrollY < 80;
    const anchor = !atTop && [...notes.querySelectorAll('#latest, details')].find(el => el.getBoundingClientRect().bottom > 72);
    const top = anchor && anchor.getBoundingClientRect().top;

    notes.innerHTML = html;
    for (const row of rows()) row.open = open.has(row.id);
    showReadMarks();

    const moved = anchor && document.getElementById(anchor.id);
    if (moved) scrollBy({ top: moved.getBoundingClientRect().top - top, behavior: 'instant' });

    const now = latest()?.dataset;
    if (now && now.shared > (before?.shared ?? 0)) {
      const link = document.createElement('a');
      link.href = '#latest';
      link.textContent = `New: ${now.title}`;
      status.replaceChildren(link);
      if (atTop && !document.hidden) markLatestRead();
    }
  }

  // The card at the top shows its entry in full, so seeing it is reading it.
  function markLatestRead() {
    const row = document.getElementById(latest()?.dataset.entry);
    if (row) markRead(row);
  }

  function connect() {
    clearTimeout(retry);
    source?.close();
    if (linkEnded) return;
    source = new EventSource(`${path}/events`);
    source.onopen = () => { document.body.classList.remove('offline'); sayConnected(); };
    source.onmessage = event => show(JSON.parse(event.data));
    source.addEventListener('gone', () => {
      linkEnded = true;
      source.close();
      document.body.classList.add('offline');
      say('This link has stopped working. Ask your GM to show your code again.');
    });
    source.onerror = () => {
      if (linkEnded) return;
      document.body.classList.add('offline');
      say('Waiting for your GM’s device. You can keep reading.');
      if (source.readyState === EventSource.CLOSED) retry = setTimeout(connect, 3000);
    };
  }

  notes.addEventListener('toggle', event => { if (event.target.open) markRead(event.target); }, true);

  // Links between entries open the entry they point to.
  document.addEventListener('click', event => {
    const target = event.target.closest('a[href^="#"]');
    const row = target && document.getElementById(target.hash.slice(1))?.closest('details');
    if (row) row.open = true;
    if (target?.hash === '#latest') { sayConnected(); markLatestRead(); }
  });

  // Phones drop the connection while locked, so reconnect on return.
  document.addEventListener('visibilitychange', () => { if (!document.hidden) connect(); });
  addEventListener('pageshow', event => { if (event.persisted) connect(); });

  remember();
  showReadMarks();
  connect();
})();
