/**
 * The `ansa` command: the outline from a shell, so an agent that can run
 * commands needs no MCP server loaded.
 */

import { MAX_TEXT_LENGTH } from '../../shared/tree.ts'
import * as ansa from './client.ts'

const USAGE = `ansa view                                  the whole outline, with ids
ansa add [--under <id>] <title>...         tasks under <id>; without --under, one new project
ansa add [--under <id>] --json <nodes>     nested: [{"text":"…","children":[…]}]
ansa rename <id> <title>
ansa done <id>
ansa undone <id>
ansa move <id> <parent-id|top> <index>     index counts from 0
ansa fold <id>                             collapse or expand
ansa rm <id>                               to the trash, kept 30 days
ansa progress <id>`

function fail(why: string): never {
  throw new Error(`${why}\n\n${USAGE}`)
}

function title(s: string): string {
  if (s.length > MAX_TEXT_LENGTH) fail(`That title is ${s.length} characters. Shorten it to ${MAX_TEXT_LENGTH}.`)
  return s
}

function nodesFrom(json: string): ansa.SubtreeInput[] {
  const check = (v: unknown): ansa.SubtreeInput[] => {
    if (!Array.isArray(v) || v.length === 0) fail('--json needs a non-empty list of {"text": …} objects.')
    return v.map((n) => {
      if (typeof n?.text !== 'string') fail('Every node in --json needs a "text" string.')
      return { text: title(n.text), ...(n.children?.length ? { children: check(n.children) } : {}) }
    })
  }
  let parsed: unknown
  try {
    parsed = JSON.parse(json)
  } catch {
    fail('--json is not valid JSON. Quote the whole list in single quotes.')
  }
  return check(parsed)
}

function add(args: string[]): Promise<string> {
  let parentId: string | null = null
  if (args[0] === '--under') {
    parentId = args[1] ?? fail('--under needs a task id.')
    args = args.slice(2)
  }
  if (args[0] === '--json') {
    if (args.length !== 2) fail('--json takes one quoted list.')
    return ansa.addSubtree(parentId, nodesFrom(args[1]))
  }
  if (args.length === 0) fail('add needs a title.')
  if (parentId === null && args.length > 1) {
    fail('A new project is one title. Quote it, or add tasks with --under <id>.')
  }
  return ansa.addSubtree(parentId, args.map((t) => ({ text: title(t) })))
}

function run([command, ...args]: string[]): Promise<string> {
  const take = (n: number) => {
    if (args.length !== n) fail(`${command} takes ${n} argument${n === 1 ? '' : 's'}, got ${args.length}.`)
    return args
  }
  switch (command) {
    case 'view':
      take(0)
      return ansa.viewTree()
    case 'add':
      return add(args)
    case 'rename': {
      const [id, t] = take(2)
      return ansa.renameTask(id, title(t))
    }
    case 'done':
    case 'undone':
      return ansa.setDone(take(1)[0], command === 'done')
    case 'move': {
      const [id, parent, index] = take(3)
      if (!/^\d+$/.test(index)) fail(`The index must be 0 or more, not "${index}".`)
      return ansa.moveTask(id, parent === 'top' ? null : parent, Number(index))
    }
    case 'fold':
      return ansa.toggleCollapsed(take(1)[0])
    case 'rm':
      return ansa.removeTask(take(1)[0])
    case 'progress':
      return ansa.progress(take(1)[0])
    case undefined:
    case 'help':
    case '--help':
      return Promise.resolve(USAGE)
    default:
      fail(`There is no "${command}" command.`)
  }
}

try {
  console.log(await run(process.argv.slice(2)))
} catch (e) {
  console.error(e instanceof Error ? e.message : e)
  process.exitCode = 1
}
