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

  const imports = [...workerSrc.matchAll(/from '\.\.\/public\/([^']+)'/g)].map(m => m[1])
  assert.ok(imports.length >= 20)
  for (const rel of imports) {
    assert.ok(existsSync(pubUrl(rel)), `Worker import missing on disk: public/${rel}`)
  }
})
