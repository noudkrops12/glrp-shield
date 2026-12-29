const $ = (s) => document.querySelector(s)
const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'Glrp-Anticheat'
const post = (naam, data = {}) => fetch(`https://${resource}/${naam}`, { method: 'POST', body: JSON.stringify(data) }).catch(() => {})
const beheer = (wat, a, b, c) => post('beheer', { wat, a, b, c })

let data = null, tab = 'Dashboard', zoek = '', gekozen = null, groot = null
const redenen = {}, duren = {}
const schermen = new Map() // speler-id -> { img, wacht }

// namen en redenen komen altijd als tekst binnen, nooit als HTML
function el(tag, klasse, ...kinderen) {
  const e = document.createElement(tag)
  if (klasse) e.className = klasse
  e.append(...kinderen.map((k) => (k instanceof Node ? k : String(k))))
  return e
}
function knop(tekst, klik, klasse) {
  const b = el('button', klasse, tekst)
  b.onclick = klik
  return b
}
function invoer(waarde, hint, wijzig) {
  const i = el('input')
  i.value = waarde
  i.placeholder = hint
  i.oninput = () => wijzig(i.value)
  return i
}
function keuze(opties, waarde, wijzig) {
  const s = el('select')
  opties.forEach(([v, n]) => s.append(new Option(n, v)))
  s.value = waarde
  s.onchange = () => wijzig(s.value)
  return s
}
const rij = (titel, sub, ...rest) => el('div', 'rij', el('div', 'wie', el('b', '', titel), el('small', '', sub)), ...rest)
const lijst = (x) => (Array.isArray(x) ? x : [])
const kop = (t) => el('div', 'kop', t)
const gebeurtenis = (h) => rij(h.naam, `${h.reden} · ${h.door} · ${h.tijd}${h.ids ? '\n' + h.ids : ''}`, el('span', `label ${h.soort}`, h.soort))
const past = (...v) => v.join(' ').toLowerCase().includes(zoek.toLowerCase())

// zoekveld dat alleen de resultaten opnieuw tekent, zodat de focus blijft
function zoeklijst(hint, maak) {
  const uit = el('main')
  uit.style.padding = 0
  uit.style.overflow = 'visible'
  const vul = () => uit.replaceChildren(...maak())
  vul()
  return [invoer(zoek, hint, (v) => { zoek = v; vul() }), uit]
}

function speler(p) {
  const kleur = p.risico >= 60 ? 'ban' : p.risico >= 25 ? 'warn' : 'ok'
  const hoofd = rij(`${p.id} · ${p.naam}${p.eigenaar ? ' (eigenaar)' : ''}`, `${p.job} · ${p.ping} ms · ${p.minuten} min online`,
    el('span', `label ${kleur}`, `risico ${p.risico}`),
    knop(gekozen === p.id ? 'Sluit' : 'Beheer', () => { gekozen = gekozen === p.id ? null : p.id; teken() }))
  if (gekozen !== p.id) return hoofd
  const reden = () => redenen[p.id] || ''
  return el('div', 'kaart', hoofd,
    el('small', '', `Health ${p.health} · Armor ${p.armor} · Positie ${p.pos} · Warns ${p.warns} · Meldingen 24u ${p.meldingen}`), el('small', '', p.ids || ''),
    el('div', 'knoppen',
      knop('Op monitor', () => kijk(p.id)), knop('Ga naar', () => beheer('goto', p.id)),
      ...(p.eigenaar ? [] : [knop('Haal hier', () => beheer('bring', p.id)), knop(p.bevroren ? 'Ontdooi' : 'Bevries', () => beheer('freeze', p.id))])),
    ...(p.eigenaar ? [] : [el('div', 'knoppen',
      invoer(reden(), 'Reden', (v) => (redenen[p.id] = v)),
      keuze([[1, '1 uur'], [24, '1 dag'], [168, '7 dagen'], [720, '30 dagen'], [0, 'Permanent']], duren[p.id] ?? 0, (v) => (duren[p.id] = v)),
      knop('Warn', () => beheer('warn', p.id, reden())), knop('Kick', () => beheer('kick', p.id, reden())),
      knop('Ban', () => beheer('ban', p.id, reden(), Number(duren[p.id] || 0)), 'rood'))]))
}

const TABS = {
  Dashboard: () => {
    const tegel = (n, t) => el('div', 'tegel', el('b', '', n), el('span', '', t))
    const uren = lijst(data.uren), top = Math.max(1, ...uren)
    const grafiek = el('div', 'grafiek', ...uren.map((n, i) => {
      const s = el('i')
      s.style.height = `${(n / top) * 100}%`
      s.title = `${23 - i} uur geleden: ${n}`
      return s
    }))
    return [el('div', 'tegels', tegel(`${lijst(data.spelers).length}/${data.max}`, 'spelers online'), tegel(data.dag, 'incidenten in 24 uur'),
      tegel(data.aantalBans, 'actieve bans'), tegel(`${data.uptime} min`, `uptime · ${data.resources} resources`)),
    kop('Incidenten per uur, laatste 24 uur'), grafiek, kop('Laatste gebeurtenissen'), ...lijst(data.logboek).slice(0, 6).map(gebeurtenis)]
  },
  Spelers: () => zoeklijst('Zoek op naam, ID of job', () => lijst(data.spelers).filter((p) => past(p.id, p.naam, p.job))
    .sort((a, b) => b.risico - a.risico).map(speler)),
  Monitor: () => {
    const spelers = lijst(data.spelers)
    const vrij = spelers.filter((p) => !schermen.has(p.id))
    const tegels = [...schermen].filter(([id]) => !groot || id === groot).map(([id, s]) => {
      const p = spelers.find((x) => x.id === id)
      return el('div', 'scherm', el('div', 'balk', el('span', 'live', '● LIVE'),
        el('div', 'wie', el('b', '', p ? `${id} · ${p.naam}` : `${id} · offline`), el('small', '', p ? `HP ${p.health} · Armor ${p.armor} · ${p.ping} ms · ${p.pos}` : '')),
        knop(groot ? 'Klein' : 'Groot', () => { groot = groot ? null : id; teken() }),
        knop('✕', () => { schermen.delete(id); if (groot === id) groot = null; teken() })), s.img, s.status)
    })
    return [schermen.size < 4 ? keuze([['', '+ Speler op monitor zetten'], ...vrij.map((p) => [p.id, `${p.id} · ${p.naam}`])], '', (v) => v && kijk(Number(v)))
      : kop('Maximaal 4 schermen tegelijk'),
    tegels.length ? el('div', `monitors${tegels.length === 1 ? ' een' : ''}`, ...tegels) : kop('Kies een speler om zijn scherm live te volgen.')]
  },
  Logboek: () => zoeklijst('Zoek op naam, reden of soort', () => lijst(data.logboek).filter((h) => past(h.naam, h.reden, h.soort)).map(gebeurtenis)),
  Bans: () => zoeklijst('Zoek op Ban ID, naam of reden', () => lijst(data.bans).filter((b) => past(b.id, b.naam, b.reden))
    .map((b) => rij(`${b.id} · ${b.naam}`, `${b.reden} · door ${b.door} op ${b.datum} · verloopt: ${b.verloopt}\n${b.ids}`,
      knop('Unban', () => beheer('unban', b.id), 'rood')))),
  Detecties: () => [kop('Test een detectie eerst op "Alleen log" voordat je hem op kick of ban zet.'),
    ...data.detecties.map((d) => rij(d.naam, d.id,
      keuze([['uit', 'Uit'], ['log', 'Alleen log'], ['warn', 'Waarschuw'], ['kick', 'Kick'], ['ban', 'Ban']], d.actie, (v) => beheer('actie', d.id, v))))],
  Instellingen: () => [kop('Discord webhooks'),
    ...[['ban', 'Bans'], ['kick', 'Kicks'], ['log', 'Meldingen'], ['join', 'Join/leave']].map(([k, naam]) => {
      const i = invoer(data.webhooks[k] || '', 'https://discord.com/api/webhooks/...', () => {})
      return rij(naam, '', i, knop('Opslaan', () => beheer('webhook', k, i.value.trim())), knop('Test', () => beheer('test', k)))
    }), kop('Opties'),
    ...[['staffInDienstVrij', 'Staff in dienst niet controleren'], ['screenshot', 'Screenshot bij kick en ban'],
      ['banHardware', 'Ban ook op hardware'], ['banIP', 'Ban ook op IP-adres']].map(([k, naam]) =>
      rij(naam, '', knop(data.opties[k] ? 'Aan' : 'Uit', () => beheer('optie', k, !data.opties[k]), data.opties[k] ? 'ok' : 'rood')))]
}

function teken() {
  $('#titel').textContent = tab
  $('#nav').replaceChildren(...Object.keys(TABS).map((n) => knop(n, () => { tab = n; zoek = ''; teken() }, n === tab ? 'actief' : '')))
  const scroll = $('#inhoud').scrollTop
  $('#inhoud').replaceChildren(...TABS[tab]())
  $('#inhoud').scrollTop = scroll
}

function kijk(id) {
  if (!schermen.has(id) && schermen.size < 4) {
    const img = el('img')
    img.alt = 'Wachten op beeld...'
    schermen.set(id, { img, status: el('small', 'status'), wacht: 0 })
  }
  groot = null
  tab = 'Monitor'
  document.activeElement?.blur()
  teken()
}
function sluit() { $('#paneel').hidden = true; post('sluit') }

$('#kruis').onclick = sluit
addEventListener('keydown', (e) => { if (e.key === 'Escape') sluit() })
// volgend beeld pas vragen als het vorige binnen is (of na 3 seconden)
setInterval(() => {
  if ($('#paneel').hidden || tab !== 'Monitor') return
  for (const [id, s] of schermen) {
    if ((groot && id !== groot) || Date.now() < s.wacht) continue
    s.wacht = Date.now() + 3000
    beheer('foto', id)
  }
}, 250)
// niet verversen terwijl er getypt of gekozen wordt
setInterval(() => {
  const bezig = ['INPUT', 'SELECT'].includes(document.activeElement?.tagName)
  if (!$('#paneel').hidden && !bezig) beheer('ververs')
}, 5000)

addEventListener('message', ({ data: m }) => {
  if (m.actie === 'toast') {
    const t = el('div', 'toast', el('b', m.data.soort, `${m.data.soort.toUpperCase()} · ${m.data.naam}`), el('div', '', m.data.reden))
    $('#toasts').prepend(t)
    setTimeout(() => t.remove(), 7000)
  } else if (m.actie === 'foto') {
    const s = schermen.get(m.data.id)
    if (!s) return
    if (m.data.beeld) s.img.src = m.data.beeld
    s.status.textContent = m.data.fout || ''
    s.wacht = Date.now() + (m.data.fout ? 2000 : 250)
  } else if (m.actie === 'open' || m.actie === 'data') {
    data = m.data
    const bezig = ['INPUT', 'SELECT'].includes(document.activeElement?.tagName)
    if (m.actie === 'open') { $('#paneel').hidden = false; post('getoond') }
    if (m.actie === 'open' || !bezig) teken()
  }
})
