{
  const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
  const menu = $('#menu'), nav = $('#nav');
  const shut = () => { nav.classList.remove('open'); menu.setAttribute('aria-expanded', 'false'); };
  menu.addEventListener('click', () => menu.setAttribute('aria-expanded', String(nav.classList.toggle('open'))));
  nav.addEventListener('click', (e) => e.target.closest('a') && shut());
  addEventListener('keydown', (e) => { if (e.key === 'Escape' && nav.classList.contains('open')) { shut(); menu.focus(); } });

  // Services: search box and group buttons
  const q = $('#find-service');
  if (q) {
    let group = '';
    const tabs = $$('.tabs button');
    const show = () => {
      const words = q.value.toLowerCase().split(/\s+/).filter(Boolean);
      let n = 0;
      $$('.grp').forEach((g) => {
        let any = false;
        $$('article', g).forEach((a) => {
          const on = (!group || g.dataset.g === group) && words.every((w) => a.dataset.t.includes(w));
          a.hidden = !on; if (on) { any = true; n++; }
        });
        g.hidden = !any;
      });
      $('#found').textContent = n ? `${n} ${n === 1 ? 'service' : 'services'}` : 'Nothing matches. Try another word, such as “leak”, or ask for a handyman.';
    };
    q.addEventListener('input', show);
    tabs.forEach((b) => b.addEventListener('click', () => { group = b.value; tabs.forEach((x) => x.setAttribute('aria-pressed', String(x === b))); show(); }));
    show();
  }

  // Forms write a message for the visitor to send themselves. Nothing is stored or sent by this website.
  $$('form[data-about]').forEach((f) => f.addEventListener('submit', (e) => {
    e.preventDefault();
    const lines = $$('input:not([type=checkbox]),select,textarea', f).filter((x) => x.value.trim()).map((x) => `${x.dataset.l}: ${x.value.trim()}`);
    const text = `Dumelang FixIt Connect. ${f.dataset.about}\n${lines.join('\n')}`;
    const box = $('.msg', f.parentNode) || f.parentNode.appendChild(Object.assign(document.createElement('div'), { className: 'msg', tabIndex: -1 }));
    box.innerHTML = '<h3>Your message is ready. It has not been sent yet.</h3><pre></pre><div class="acts"></div><p role="status"></p>';
    $('pre', box).textContent = text;
    const acts = $('.acts', box), say = (t) => { $('[role=status]', box).textContent = t; };
    const link = (label, href, cls) => acts.append(Object.assign(document.createElement('a'), { className: 'btn ' + cls, href, textContent: label }));
    if (SITE.wa) link('Send on WhatsApp', `https://wa.me/${SITE.wa}?text=${encodeURIComponent(text)}`, 'hot');
    if (SITE.email) link('Send by email', `mailto:${SITE.email}?subject=${encodeURIComponent(f.dataset.about)}&body=${encodeURIComponent(text)}`, '');
    const copy = Object.assign(document.createElement('button'), { type: 'button', className: 'btn', textContent: 'Copy message' });
    copy.addEventListener('click', async () => { try { await navigator.clipboard.writeText(text); say('Copied.'); } catch { say('Could not copy. Press and hold the message to copy it.'); } });
    acts.append(copy);
    if (!SITE.wa && !SITE.email) say('Our WhatsApp number and email address are not set up yet, so there is nowhere to send it for now.');
    box.scrollIntoView({ block: 'center' }); box.focus({ preventScroll: true });
  }));
}
