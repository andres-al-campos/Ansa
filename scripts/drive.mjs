// Drives Ansa's web features the way a user would, against `./build.sh web
// --no-auth`. Each drive makes its own project and deletes it for good at the
// end, so the local tree is left as it was found. Screenshots and exports land
// in drive-out/ as the evidence.
//
//   npm run drive                 every drive
//   npm run drive -- trash sync   just these
//   npm run drive -- --clean      remove projects left by an interrupted run
import { execFileSync } from 'node:child_process'
import { chromium } from 'playwright'
import { Client } from '@modelcontextprotocol/sdk/client/index.js'
import { StdioClientTransport } from '@modelcontextprotocol/sdk/client/stdio.js'
import { mkdirSync, readFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import { fileURLToPath } from 'node:url'

const ROOT = fileURLToPath(new URL('..', import.meta.url))

const APP = process.env.ANSA_APP ?? 'http://localhost:5173'
const API = process.env.ANSA_API ?? 'http://127.0.0.1:8787'
const OUT = process.env.DRIVE_OUT ?? `${ROOT}drive-out`
const only = process.argv.slice(2)

// A mistyped name would otherwise filter out every drive and pass. Names are
// read from this file's own text, the way tests/feature-map.mjs reads them.
const known = [...readFileSync(fileURLToPath(import.meta.url), 'utf8').matchAll(/^await drive\('([^']+)'/gm)].map((m) => m[1])
const unknown = only.filter((name) => name !== '--clean' && !known.includes(name))
if (unknown.length) {
  console.error(`No drive named ${unknown.map((name) => `"${name}"`).join(', ')}. Fix the name and rerun.`)
  console.error(`The ones there: ${known.join(', ')}`)
  process.exit(1)
}
mkdirSync(OUT, { recursive: true })

const health = await fetch(`${API}/api/health`).then((r) => r.json()).catch(() => null)
if (health?.auth !== 'dev') {
  console.error(`The local stack isn't up in dev auth (${API}/api/health said ${JSON.stringify(health)}).`)
  console.error('Start it with ./build.sh web --no-auth, then rerun.')
  process.exit(1)
}

let browser
try {
  browser = await chromium.launch()
} catch {
  console.error("Playwright's Chromium isn't installed. Run: npx playwright install chromium")
  process.exit(1)
}
const context = await browser.newContext({ viewport: { width: 1280, height: 800 }, acceptDownloads: true })
let failed = 0
let ran = 0

async function newPage() {
  const page = await context.newPage()
  page.errors = []
  page.on('pageerror', (e) => page.errors.push(e.message))
  await page.goto(APP)
  await page.getByRole('complementary').getByRole('button', { name: '+ New project' }).waitFor()
  return page
}

const row = (page, text) => page.locator('.row', { has: page.locator('.label-text', { hasText: new RegExp(`^${text}$`) }) })
const indent = async (page, text) => parseInt(await row(page, text).evaluate((r) => r.style.paddingLeft))
async function expect(cond, message) {
  if (!(await cond)) throw new Error(message)
}
async function until(fn, message, ms = 5000) {
  const end = Date.now() + ms
  while (Date.now() < end) {
    if (await fn()) return
    await new Promise((r) => setTimeout(r, 100))
  }
  throw new Error(message)
}

// A project with Parent > (Child A, Child B), opened.
async function makeProject(page, name) {
  await page.getByRole('complementary').getByRole('button', { name: '+ New project' }).click()
  await page.keyboard.type(name)
  await page.keyboard.press('Enter')
  await page.getByRole('heading', { name, level: 1 }).waitFor()
  await page.keyboard.type('Parent')
  await page.keyboard.press('Enter')
  await page.keyboard.type('Child A')
  await page.keyboard.press('Tab')
  await page.keyboard.press('Enter')
  await page.keyboard.type('Child B')
  await page.keyboard.press('Enter')
  await page.keyboard.press('Escape')
  await row(page, 'Child B').waitFor()
}

const exactly = (text) => new RegExp(`^${text.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}$`)
const sidebar = (page) => page.getByRole('complementary')
const trashEntry = (page, text) => page.locator('.trash-list li', { has: page.locator('.trash-text', { hasText: exactly(text) }) })

async function openTrash(page) {
  await sidebar(page).getByRole('button', { name: 'Trash', exact: true }).click()
  await page.locator('.trash-list, .trash-status').first().waitFor()
  await until(async () => (await page.locator('.trash-status', { hasText: 'Loading' }).count()) === 0, 'Trash never loaded')
}

// Home card's delete moves the project to Trash; Trash's Delete removes it for good.
async function deleteProject(page, name) {
  await page.getByRole('button', { name: 'Ansa', exact: true }).click()
  const card = page.locator('.proj-card', { hasText: name })
  await card.hover()
  await page.getByRole('button', { name: `Delete ${name}`, exact: true }).click()
  await page.getByRole('button', { name: `Confirm delete ${name}`, exact: true }).click()
  await until(async () => (await card.count()) === 0, `${name} still on Home after delete`)
  await openTrash(page)
  await trashEntry(page, name).getByRole('button', { name: 'Delete' }).click()
  await until(async () => (await trashEntry(page, name).count()) === 0, `${name} still in Trash after Delete`)
}

async function drive(name, fn) {
  if (only.length && !only.includes(name)) return
  const project = `drive ${name} ${Date.now()}`
  const page = await newPage()
  ran++
  try {
    await fn(page, project)
    if (page.errors.length) throw new Error(`page threw: ${page.errors.join('; ')}`)
    console.log(`  ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`  FAIL  ${name}\n          ${e.message.split('\n')[0]}`)
  } finally {
    await page.screenshot({ path: `${OUT}/${name}.png` }).catch(() => {})
    await deleteProject(page, project).catch((e) => console.log(`        cleanup: ${e.message.split('\n')[0]}`))
    await page.close()
  }
}

if (only[0] === '--clean') {
  // Leftovers from an interrupted run: every project named "drive …".
  const page = await newPage()
  await page.getByRole('button', { name: 'Ansa', exact: true }).click()
  for (const name of await page.locator('.proj-card-title').allTextContents()) {
    if (name.startsWith('drive ')) await deleteProject(page, name).then(() => console.log(`  removed ${name}`))
  }
  await browser.close()
  process.exit(0)
}

await drive('outline', async (page, project) => {
  await makeProject(page, project)
  await expect((await indent(page, 'Child A')) > (await indent(page, 'Parent')), 'Child A is not nested under Parent')
  await page.reload()
  await row(page, 'Child B').waitFor()
  await expect((await indent(page, 'Child B')) > (await indent(page, 'Parent')), 'nesting lost on reload')
})

await drive('check-off', async (page, project) => {
  await makeProject(page, project)
  const parent = page.getByRole('checkbox', { name: 'Parent' })
  await page.getByRole('checkbox', { name: 'Child A' }).click()
  await expect((await parent.getAttribute('aria-checked')) === 'false', 'Parent done with one child open')
  await page.getByRole('checkbox', { name: 'Child B' }).click()
  await until(async () => (await parent.getAttribute('aria-checked')) === 'true', 'Parent not done after both children')
  await page.getByRole('checkbox', { name: 'Child A' }).click()
  await until(async () => (await parent.getAttribute('aria-checked')) === 'false', 'unticking a child left the parent done')
})

await drive('check-off-home', async (page, project) => {
  await makeProject(page, project)
  const meta = async () => {
    await page.getByRole('button', { name: 'Ansa', exact: true }).click()
    const text = await page.locator('.proj-card', { hasText: project }).locator('.proj-card-meta').textContent()
    await sidebar(page).getByRole('button', { name: project, exact: true }).click()
    await row(page, 'Child A').waitFor()
    return text.trim()
  }
  const before = await meta()
  await page.getByRole('checkbox', { name: 'Child A' }).click()
  const half = await meta()
  await page.getByRole('checkbox', { name: 'Child B' }).click()
  const after = await meta()
  console.log(`          Home card: "${before}" → "${half}" → "${after}"`)
  await expect(before !== half && half !== after, 'the Home card count did not move')
})

await drive('reorganize-drag', async (page, project) => {
  await makeProject(page, project)
  const from = await row(page, 'Child B').locator('.bullet').boundingBox()
  const to = await row(page, 'Parent').boundingBox()
  await page.mouse.move(from.x + from.width / 2, from.y + from.height / 2)
  await page.mouse.down()
  await page.waitForTimeout(400)
  await page.mouse.move(to.x + to.width / 3, to.y + to.height / 2, { steps: 15 })
  await page.waitForTimeout(200)
  await page.screenshot({ path: `${OUT}/reorganize-mid-drag.png` })
  // The card rides level with the pointer and never covers the line's dot,
  // which shows how deep the drop goes. Hardest with the pointer on a bullet.
  const mark = await row(page, 'Parent').locator('.bullet').boundingBox()
  for (const part of [0.1, 0.5, 0.9]) {
    const x = mark.x + mark.width / 2
    const y = to.y + to.height * part
    await page.mouse.move(x, y, { steps: 3 })
    await page.waitForTimeout(100)
    if (part === 0.5) await page.screenshot({ path: `${OUT}/reorganize-on-bullet.png` })
    const card = await page.locator('.drag-ghost').boundingBox()
    const dot = await page.locator('.row.drop-after, .row.drop-before').evaluate(
      (r) => r.getBoundingClientRect().left + parseFloat(r.style.getPropertyValue('--drop-x')) + 3)
    await expect(card.x > dot, `the card covers the line's dot at ${part} of Parent`)
    await expect(Math.abs(card.y + card.height / 2 - y) < 1.5 && card.x - x < 40, `the card is away from the pointer at ${part} of Parent`)
  }
  await page.mouse.move(to.x + to.width / 3, to.y + to.height / 2, { steps: 5 })
  await page.waitForTimeout(200)
  const labels = (cls) => page.locator(`.row.${cls} .label-text`).allTextContents()
  await expect((await labels('lit')).join(',') === 'Parent,Child A,Child B', `lit while over Parent: ${await labels('lit')}`)
  await expect((await labels('lifted')).join(',') === 'Child B', `greyed as the old place: ${await labels('lifted')}`)
  // Back on its own place: nothing is lit, and letting go moves nothing.
  await page.mouse.move(from.x + 60, from.y + from.height / 2, { steps: 8 })
  await page.waitForTimeout(200)
  await page.screenshot({ path: `${OUT}/reorganize-put-back.png` })
  await expect((await labels('lit')).length === 0, 'a group is lit while over the old place')
  await page.mouse.up()
  await page.waitForTimeout(300)
  const kept = await page.locator('.row .label-text').allTextContents()
  await expect(kept.join(',') === 'Parent,Child A,Child B', `order after putting it back is ${kept.join(', ')}`)
  // Fold Parent, hold over it until it opens, then drop into it.
  await page.keyboard.press('Escape')
  await row(page, 'Child B').locator('.label-text').click()
  await page.keyboard.press('Shift+Tab')
  await page.keyboard.press('Escape')
  await row(page, 'Parent').locator('.bullet').click()
  await until(async () => (await row(page, 'Child A').count()) === 0, 'Parent did not fold')
  await page.waitForTimeout(400)
  const start = await row(page, 'Child B').locator('.bullet').boundingBox()
  await page.mouse.move(start.x + start.width / 2, start.y + start.height / 2)
  await page.mouse.down()
  await page.mouse.move(to.x + to.width / 3, to.y + to.height / 2, { steps: 15 })
  await until(async () => (await row(page, 'Child A').count()) === 1, 'holding over folded Parent did not open it')
  await page.waitForTimeout(400)
  await page.screenshot({ path: `${OUT}/reorganize-held-open.png` })
  await page.mouse.up()
  await page.waitForTimeout(500)
  const order = await page.locator('.row .label-text').allTextContents()
  await expect(order.join(',') === 'Parent,Child B,Child A', `order after drag is ${order.join(', ')}`)
  await expect((await indent(page, 'Child B')) > (await indent(page, 'Parent')), 'Child B is not inside Parent')
})

// Dragging past a list of childless tasks must not blink: the box stays, one
// ring moves. A group folds while it's carried, and opens where it lands.
await drive('reorganize-steady', async (page, project) => {
  await makeProject(page, project)
  await row(page, 'Child B').locator('.label-text').click()
  await page.keyboard.press('End')
  for (const name of ['Child C', 'Child D', 'Child E', 'After']) {
    await page.keyboard.press('Enter')
    await page.keyboard.type(name)
    if (name === 'After') await page.keyboard.press('Shift+Tab')
  }
  await page.keyboard.press('Escape')
  await page.waitForTimeout(300)
  const grab = async (name) => {
    const b = await row(page, name).locator('.bullet').boundingBox()
    const at = { x: b.x + b.width / 2, y: b.y + b.height / 2 }
    await page.mouse.move(at.x, at.y)
    await page.mouse.down()
    return at
  }
  const mid = async (name, part = 0.5) => {
    const b = await row(page, name).boundingBox()
    return b.y + b.height * part
  }
  const texts = (sel) => page.locator(`${sel} .label-text`).allTextContents().then((t) => t.join(','))
  const order = () => texts('.row')

  const from = await grab('Child E')
  await page.mouse.move(from.x, from.y - 8, { steps: 3 })
  await page.mouse.move(from.x, await mid('Child D', 0.9), { steps: 3 })
  await page.waitForTimeout(100)
  const boxes = new Set()
  for (let y = await mid('Child D', 0.9); y > (await mid('Child A', 0.1)); y -= 3) {
    await page.mouse.move(from.x + (Math.round(y) % 3) - 1, y)
    boxes.add(await texts('.row.lit'))
    const rings = await page.locator('.row.drop-parent, .scope-title.drop-parent').count()
    await expect(rings === 1, `${rings} tasks wear the ring at once`)
  }
  await expect(boxes.size === 1, `the box changed while passing childless tasks: ${[...boxes].join(' | ')}`)
  await page.mouse.move(from.x, await mid('Child B'))
  await page.waitForTimeout(200)
  await page.screenshot({ path: `${OUT}/reorganize-leaf.png` })
  await expect((await texts('.row.drop-parent')) === 'Child B', `the ring is on ${await texts('.row.drop-parent')}`)
  // Just under Child B, slid right: inside it, the same as its row.
  await page.mouse.move(from.x + 14, await mid('Child B', 0.9))
  await page.waitForTimeout(300)
  await expect((await texts('.row.drop-parent')) === 'Child B', `sliding right under Child B rings ${await texts('.row.drop-parent')}`)
  await expect((await page.locator('.drop-wash:not(.on)').count()) === 0, 'a box that faded out is still in the page')
  // The gap in Child A and B, one lane left: after all of Parent, line and all.
  const lane = await row(page, 'Parent').locator('.bullet').boundingBox()
  await page.mouse.move(lane.x - 4, await mid('Child A', 0.95))
  await page.waitForTimeout(200)
  await page.screenshot({ path: `${OUT}/reorganize-lane.png` })
  await expect((await texts('.row.drop-after')) === 'Child E', `the line is under ${await texts('.row.drop-after')}`)
  await page.mouse.up()
  await page.waitForTimeout(400)
  await expect((await order()) === 'Parent,Child A,Child B,Child C,Child D,Child E,After', `after the outdent: ${await order()}`)
  await expect((await indent(page, 'Child E')) === (await indent(page, 'Parent')), 'Child E is not beside Parent')

  const parent = await grab('Parent')
  await page.mouse.move(parent.x, parent.y + 8, { steps: 3 })
  await page.waitForTimeout(400)
  await expect((await order()) === 'Parent,Child E,After', `carrying Parent shows ${await order()}`)
  await page.mouse.move(parent.x, await mid('After', 0.95), { steps: 6 })
  await page.waitForTimeout(200)
  await page.screenshot({ path: `${OUT}/reorganize-group.png` })
  await page.mouse.up()
  await page.waitForTimeout(400)
  await expect((await order()) === 'Child E,After,Parent,Child A,Child B,Child C,Child D', `after moving Parent: ${await order()}`)

  // The empty space under the list, well to the right: last, at the top level.
  const a = await grab('Child A')
  await page.mouse.move(a.x, a.y + 8, { steps: 3 })
  await page.mouse.move(a.x + 120, (await mid('Child D', 1)) + 90, { steps: 6 })
  await page.waitForTimeout(200)
  await page.screenshot({ path: `${OUT}/reorganize-end.png` })
  await page.mouse.up()
  await page.waitForTimeout(400)
  await expect((await order()) === 'Child E,After,Parent,Child B,Child C,Child D,Child A', `dropped under the list: ${await order()}`)
  await expect((await indent(page, 'Child A')) === (await indent(page, 'Parent')), 'dropped under the list, Child A is not at the top level')
})

await drive('reorganize-keys', async (page, project) => {
  await makeProject(page, project)
  await row(page, 'Child B').locator('.label-text').click()
  await page.keyboard.press('Alt+ArrowUp')
  await page.keyboard.press('Escape')
  await page.waitForTimeout(300)
  let order = await page.locator('.row .label-text').allTextContents()
  await expect(order.join(',') === 'Parent,Child B,Child A', `⌥↑ gave ${order.join(', ')}`)
  await row(page, 'Child B').locator('.label-text').click()
  await page.keyboard.press('Shift+Tab')
  await page.keyboard.press('Escape')
  await page.waitForTimeout(300)
  await expect((await indent(page, 'Child B')) === (await indent(page, 'Parent')), 'Shift+Tab did not outdent Child B')
  await page.reload()
  await row(page, 'Child B').waitFor()
  order = await page.locator('.row .label-text').allTextContents()
  await expect(order.indexOf('Child B') > order.indexOf('Parent'), `after reload: ${order.join(', ')}`)
  await expect((await indent(page, 'Child B')) === (await indent(page, 'Parent')), 'outdent lost on reload')
})

await drive('backup', async (page, project) => {
  await makeProject(page, project)
  await page.locator('summary', { hasText: 'Backup & transfer' }).click()
  const exportOnce = async (name) => {
    const [download] = await Promise.all([page.waitForEvent('download'), page.getByRole('button', { name: 'Export', exact: true }).click()])
    const path = `${OUT}/${name}`
    await download.saveAs(path)
    return path
  }
  const first = await exportOnce('backup-1.json')
  const firstText = readFileSync(first, 'utf8')
  await expect(firstText.includes(project) && firstText.includes('Child B'), 'the export is missing the project')
  page.once('dialog', (d) => d.accept())
  await page.locator('input[type=file]').setInputFiles(first)
  await page.waitForTimeout(1500)
  await page.reload()
  await page.getByRole('button', { name: 'Ansa', exact: true }).waitFor()
  await page.locator('summary', { hasText: 'Backup & transfer' }).click()
  const second = readFileSync(await exportOnce('backup-2.json'), 'utf8')
  // The import writes pinned: false where the export left it out; same tree.
  // Key order can differ too, so compare each node's sorted entries.
  const norm = (text) =>
    JSON.stringify(
      JSON.parse(text).map((n) => Object.entries(n).filter(([k, v]) => !(k === 'pinned' && v === false)).sort(([a], [b]) => a.localeCompare(b))),
    )
  await expect(norm(second) === norm(firstText), 'an export after importing the first export differs from it')
})

await drive('get-around', async (page, project) => {
  await makeProject(page, project)
  await row(page, 'Parent').hover()
  await page.getByRole('button', { name: 'Zoom into Parent' }).click()
  await page.getByRole('heading', { name: 'Parent', level: 1 }).waitFor()
  const crumbs = page.getByRole('navigation', { name: 'Breadcrumb' })
  await expect(crumbs.getByRole('button', { name: project }).isVisible(), 'breadcrumb does not name the project')
  await page.reload()
  await page.getByRole('heading', { level: 1 }).waitFor()
  const title = await page.getByRole('heading', { level: 1 }).textContent()
  await expect(title === project, `reload opened "${title}", not the project`)
})

await drive('pin', async (page, project) => {
  await makeProject(page, project)
  await row(page, 'Child A').hover()
  await page.getByRole('button', { name: 'Zoom into Child A' }).click()
  await page.getByRole('button', { name: 'Pin Child A' }).click()
  const side = page.getByRole('complementary')
  await until(async () => (await side.getByText('Child A').count()) > 0, 'Child A not in the sidebar after pinning')
})

await drive('trash', async (page, project) => {
  await makeProject(page, project)
  await row(page, 'Child B').locator('.label-text').click()
  await page.keyboard.press('ControlOrMeta+Backspace')
  await until(async () => (await row(page, 'Child B').count()) === 0, 'Child B still shown after delete')
  await openTrash(page)
  const entry = page.locator('.trash-list li', { hasText: project }).filter({ has: page.locator('.trash-text', { hasText: exactly('Child B') }) })
  await page.screenshot({ path: `${OUT}/trash-open.png` })
  await entry.getByRole('button', { name: 'Restore' }).click()
  await until(async () => (await entry.count()) === 0, 'the entry is still in Trash after Restore')
  await sidebar(page).getByRole('button', { name: project, exact: true }).click()
  await until(async () => (await row(page, 'Child B').count()) === 1, 'Child B not back after restore')
  await expect((await indent(page, 'Child B')) > (await indent(page, 'Parent')), 'Child B restored to the wrong place')
})

await drive('sync', async (page, project) => {
  await makeProject(page, project)
  const other = await newPage()
  try {
    await sidebar(other).getByRole('button', { name: project, exact: true }).click()
    await row(other, 'Child A').waitFor()
    await row(page, 'Child A').locator('.label-text').click()
    await page.keyboard.press('End')
    await page.keyboard.type(' renamed')
    // Enter commits and opens an empty row; Escape drops the empty row.
    await page.keyboard.press('Enter')
    await page.keyboard.press('Escape')
    await until(async () => (await row(other, 'Child A renamed').count()) === 1, 'the other tab did not show the rename', 8000)
  } finally {
    await other.screenshot({ path: `${OUT}/sync-other.png` })
    await other.close()
  }
})

await drive('mcp', async (page, project) => {
  await makeProject(page, project)
  const id = await row(page, 'Child A').getAttribute('data-id')
  // Launched the way an MCP client launches it.
  const transport = new StdioClientTransport({
    command: `${ROOT}node_modules/.bin/tsx`,
    args: [`${ROOT}mcp/src/index.ts`],
    env: { ...process.env, ANSA_API: API },
    stderr: 'pipe',
  })
  const client = new Client({ name: 'drive', version: '0' })
  await client.connect(transport)
  try {
    const view = await client.callTool({ name: 'view_tree', arguments: {} })
    const viewText = view.content.map((c) => c.text).join('')
    await expect(viewText.includes(id), "view_tree doesn't list the project the browser just made")
    await client.callTool({ name: 'rename_task', arguments: { id, text: 'Child A via MCP' } })
    await until(async () => (await row(page, 'Child A via MCP').count()) === 1, 'the browser did not show the MCP rename', 8000)
  } finally {
    await client.close()
  }
  // The `ansa` command, through the script a shell runs.
  execFileSync(`${ROOT}mcp/ansa`, ['rename', id, 'Child A via command'], { env: { ...process.env, ANSA_API: API } })
  await until(async () => (await row(page, 'Child A via command').count()) === 1, "the browser did not show the ansa command's rename", 8000)
})

// axe-core's WCAG 2.2 A/AA rules on Home and a project, in both themes, and the
// ⋯ menu from the keyboard: Enter opens it on its first item, the arrows move,
// Escape closes it back onto the button.
await drive('a11y', async (page, project) => {
  const axe = readFileSync(createRequire(import.meta.url).resolve('axe-core/axe.min.js'), 'utf8')
  const audit = async (where) => {
    await page.evaluate(axe)
    const found = await page.evaluate(async () => {
      const r = await window.axe.run(document, { runOnly: { type: 'tag', values: ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa'] } })
      return r.violations.map((v) => `${v.id} at ${v.nodes.slice(0, 3).map((n) => n.target.join(' ')).join(', ')}`)
    })
    await expect(!found.length, `axe found WCAG violations on ${where}: ${found.join('; ')}. See https://dequeuniversity.com/rules/axe/ for each rule id.`)
  }
  for (const scheme of ['light', 'dark']) {
    await page.emulateMedia({ colorScheme: scheme })
    await page.waitForTimeout(300)
    await audit(`Home (${scheme})`)
  }
  await makeProject(page, project)
  for (const scheme of ['light', 'dark']) {
    await page.emulateMedia({ colorScheme: scheme })
    // Colors ease over .12s when the scheme flips; auditing mid-fade measured the
    // brand halfway between its dark and light shades and failed it.
    await page.waitForTimeout(300)
    await audit(`a project (${scheme})`)
  }
  await page.emulateMedia({ colorScheme: null })
  const focused = () => page.evaluate(() => document.activeElement?.textContent?.trim() || document.activeElement?.getAttribute('aria-label'))
  await sidebar(page).getByRole('button', { name: 'Project actions' }).first().focus()
  await page.keyboard.press('Enter')
  await until(async () => (await focused()) === 'Rename', `Enter on ⋯ left focus on "${await focused()}", not the menu's first item (Rename)`)
  await page.keyboard.press('ArrowDown')
  await expect((await focused()) !== 'Rename', 'ArrowDown in the ⋯ menu did not move off Rename')
  await page.keyboard.press('Escape')
  await until(async () => (await focused()) === 'Project actions', `Escape left focus on "${await focused()}", not the ⋯ button`)
})

await browser.close()
if (!ran) {
  console.error('No drives ran, so nothing was checked. Run `npm run drive` for all of them, or name one.')
  process.exit(1)
}
console.log(failed ? `${failed} failed` : 'all passed')
process.exit(failed ? 1 : 0)
