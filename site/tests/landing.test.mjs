import test from 'node:test'
import assert from 'node:assert/strict'
import { readFileSync, existsSync } from 'node:fs'
import vm from 'node:vm'

const pubUrl = p => new URL('../public/' + p, import.meta.url)
const read = p => readFileSync(pubUrl(p), 'utf8')
const html = read('index.html')
const workerSrc = readFileSync(new URL('../src/worker.js', import.meta.url), 'utf8')

test('structured data, FAQ parity, and local section anchors', () => {
  const ld = html.match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/)
  assert.ok(ld, 'JSON-LD script missing')
  const graph = JSON.parse(ld[1])['@graph']
  assert.ok(graph.some(x => x['@type'] === 'SoftwareApplication'))

  const faqNode = graph.find(x => x['@type'] === 'FAQPage')
  assert.ok(faqNode, 'FAQPage JSON-LD missing')
  const visibleQuestions = [...html.matchAll(/<details class="faq-item[\s\S]*?<summary>([\s\S]*?)<\/summary>/g)].map(m => m[1].trim())
  const ldQuestions = faqNode.mainEntity.map(q => q.name.trim())
  assert.deepEqual(visibleQuestions, ldQuestions)

  for (const id of ['akis', 'paneller', 'alanlar', 'kopru', 'yerel', 'araclar', 'nitorel', 'kurulum', 'sss']) {
    assert.equal((html.match(new RegExp('id="' + id + '"', 'g')) || []).length, 1, `Expected unique id="${id}"`)
  }
  for (const id of ['alanlar', 'kopru', 'kurulum']) {
    assert.ok(html.includes('href="#' + id + '"') || html.includes('href="/#' + id + '"'))
  }
})

test('workspace guide example supports selection and arrow keys', () => {
  const script = html.match(/<script>\s*(\(\(\) => \{\s*const tabs = \[\.\.\.document\.querySelectorAll\('\.guide-tabs[\s\S]*?)<\/script>/)
  assert.ok(script, 'guide-tabs keyboard script missing')
  const tabs = Array.from({ length: 3 }, (_, i) => ({
    id: 'guide-' + i,
    attrs: {},
    events: {},
    focus() { this.focused = true },
    setAttribute(k, v) { this.attrs[k] = v },
    addEventListener(k, v) { this.events[k] = v }
  }))
  const nodes = Object.fromEntries(
    ['guide-panel', 'guide-title', 'guide-desc'].map(id => [id, { setAttribute(k, v) { this[k] = v } }])
  )
  vm.runInNewContext(script[1], {
    document: { querySelectorAll: () => tabs, getElementById: id => nodes[id] }
  })
  tabs[1].events.click()
  assert.equal(nodes['guide-title'].textContent, 'Düşün & Üret (7–8)')
  tabs[1].events.keydown({ key: 'ArrowRight', preventDefault() {} })
  assert.equal(nodes['guide-title'].textContent, 'Gözden Geçir & Kişisel (9–10)')
  assert.equal(tabs[2].attrs['aria-selected'], 'true')
  assert.equal(tabs[2].focused, true)
})

test('version, self-hosted assets, privacy copy, and worker bundle agree', () => {
  const version = JSON.parse(read('version.json')).version
  assert.match(version, /^\d+\.\d+\.\d+-\d+$/)
  assert.ok(html.includes('v' + version))
  assert.doesNotMatch(html, /fonts\.googleapis\.com|fonts\.gstatic\.com/)
  assert.match(read('gizlilik.html'), /libsecret/)
  assert.match(read('llms-full.txt'), /operation_id/)

  assert.equal(JSON.parse(html.match(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/)[1])['@graph'].find(x => x['@type'] === 'SoftwareApplication').softwareVersion, version)

  const imports = [...workerSrc.matchAll(/from '\.\.\/public\/([^']+)'/g)].map(m => m[1])
  assert.ok(imports.length >= 20)
  for (const rel of imports) {
    assert.ok(existsSync(pubUrl(rel)), `Worker import missing on disk: public/${rel}`)
  }
})

test('0.2.0 appearance preview, interactive controls, asset routing and release link', () => {
  assert.equal((html.match(/id="gorunum"/g) || []).length, 1)
  assert.ok(html.includes('href="#gorunum"'))
  const releaseVersion = JSON.parse(read('version.json')).version
  const releaseUrl = 'https://github.com/ahmetcanal/nitorel-locus/releases/tag/v' + releaseVersion
  assert.equal(html.match(/class="[^"]*custom-release-link[^"]*" href="([^"]+)"/)?.[1], releaseUrl)
  assert.match(html, /gerçek sistem ayarlarını değiştirmez/)
  assert.match(workerSrc, /'\/img\/locus-synapse-preview\.webp': \[locusSynapse, 'image\/webp'/)
  assert.ok(existsSync(pubUrl('img/locus-synapse-preview.webp')))
  for (const file of ['llms.txt', 'llms-full.txt']) {
    assert.match(read(file), /Island/)
    assert.ok(read(file).split(/\s+/).some(token => token === releaseUrl))
  }
  const script = html.match(/<script id="appearance-preview-script">([\s\S]*?)<\/script>/)
  assert.ok(script)
  const styles = {}
  const desktop = {dataset: {}, style: {setProperty: (k, v) => styles[k] = v}}
  const button = (custom, value) => ({
    dataset: {custom, value},
    attrs: {}, events: {},
    addEventListener(k, fn) { this.events[k] = fn },
    setAttribute(k, v) { this.attrs[k] = v }
  })
  const buttons = [...html.matchAll(/data-custom="([^"]+)" data-value="([^"]+)"/g)].map(m => button(m[1], m[2]))
  const root = {querySelectorAll: () => buttons}
  const system = {matches: true, addEventListener(_, fn) { this.change = fn }}
  const range = value => ({value, addEventListener(_, fn) { this.input = fn }})
  const opacity = range('92'), corners = range('24')
  const nodes = {
    'appearance-preview': root,
    'custom-desktop': desktop,
    'custom-size': {},
    'custom-opacity': opacity,
    'custom-opacity-value': {},
    'custom-corners': corners,
    'custom-corners-value': {}
  }
  vm.runInNewContext(script[1], {
    document: {getElementById: id => nodes[id]},
    window: {matchMedia: () => system}
  })
  const click = (group, value) => {
    const chosen = buttons.find(b => b.dataset.custom === group && b.dataset.value === value)
    assert.ok(chosen)
    chosen.events.click()
    assert.equal(chosen.attrs['aria-pressed'], 'true')
    assert.ok(buttons.filter(b => b.dataset.custom === group && b !== chosen).every(b => b.attrs['aria-pressed'] === 'false'))
  }
  assert.equal(desktop.dataset.mode, 'dark')
  system.matches = false
  system.change()
  assert.equal(desktop.dataset.mode, 'light')
  click('mode', 'dark')
  system.change()
  assert.equal(desktop.dataset.mode, 'dark')
  click('mode', 'system')
  assert.equal(desktop.dataset.mode, 'light')
  click('accent', '#79C9A1')
  assert.equal(styles['--demo-accent'], '#79C9A1')
  click('size', 'compact')
  assert.equal(nodes['custom-size'].textContent, '560 × 620')
  const compact = [parseInt(styles['--demo-width']), parseInt(styles['--demo-height'])]
  click('size', 'spacious')
  assert.equal(nodes['custom-size'].textContent, '900 × 860')
  assert.ok(parseInt(styles['--demo-width']) > compact[0])
  assert.ok(parseInt(styles['--demo-height']) > compact[1])
  click('scope', 'desktop')
  assert.equal(desktop.dataset.scope, 'desktop')
  click('island', 'off')
  assert.equal(desktop.dataset.island, 'off')
  click('island', 'on')
  assert.equal(desktop.dataset.island, 'on')
  opacity.value = '75'
  opacity.input()
  assert.equal(styles['--demo-opacity'], '0.75')
  assert.equal(nodes['custom-opacity-value'].textContent, '75%')
  corners.value = '8'
  corners.input()
  assert.equal(nodes['custom-corners-value'].textContent, '8 px')
  assert.ok(parseFloat(styles['--demo-radius']) < 10)
})

test('the release key is served and every install guide names it', () => {
  const fingerprint = 'EE580BE2D108B1D70D12A7C57F626B84181AA3E1'
  assert.match(read('nitorel-release.asc'), /^-----BEGIN PGP PUBLIC KEY BLOCK-----\n/)
  assert.match(workerSrc, /'\/nitorel-release\.asc': \[releaseKey, TEXT_TYPE/)
  const readme = readFileSync(new URL('../../README.md', import.meta.url), 'utf8')
  for (const guide of [html, read('llms-full.txt'), readme]) {
    assert.ok(guide.includes('https://locus.nitorel.com/nitorel-release.asc'))
    assert.ok(guide.includes('--lsign-key ' + fingerprint))
  }
})

test('scenes match the app and media supports byte ranges', async () => {
  const scenes = JSON.parse(readFileSync(new URL('../../bridge/scenes.json', import.meta.url), 'utf8'))
  for (const { id, name, accent } of scenes) {
    const slug = id.replace(/^\d+-/, '')
    assert.ok(html.includes(`data-scene="${slug}" style="--c:${accent.toLowerCase()}"`), name)
    for (const file of [`${slug}.mp4`, `${slug}.webp`, `${slug}-thumb.webp`]) {
      assert.ok(existsSync(pubUrl('media/' + file)), file)
    }
  }

  // Bundled imports are irrelevant here, so stub them to run the real handler.
  const src = workerSrc
    .replace(/^import (\w+Loop) from .*$/gm, "const $1 = new TextEncoder().encode('0123456789').buffer")
    .replace(/^import (\w+) from .*$/gm, "const $1 = ''")
  const worker = (await import('data:text/javascript,' + encodeURIComponent(src))).default
  const get = (path, range) => worker.fetch(new Request('https://locus.nitorel.com' + path, range ? { headers: { range } } : {}))

  const full = await get('/media/synapse.mp4')
  assert.equal(full.status, 200)
  assert.equal(full.headers.get('content-type'), 'video/mp4')
  for (const [range, body, header] of [['bytes=0-1', '01', 'bytes 0-1/10'], ['bytes=7-', '789', 'bytes 7-9/10'], ['bytes=-2', '89', 'bytes 8-9/10'], ['bytes=5-99', '56789', 'bytes 5-9/10']]) {
    const part = await get('/media/synapse.mp4', range)
    assert.equal(part.status, 206)
    assert.equal(part.headers.get('content-range'), header)
    assert.equal(await part.text(), body)
  }
  assert.equal((await get('/media/synapse.mp4', 'bytes=10-')).status, 416)
  assert.equal((await get('/media/missing.mp4')).status, 404)
  assert.equal((await get('/')).status, 200)
})
