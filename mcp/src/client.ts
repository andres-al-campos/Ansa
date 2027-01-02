/**
 * What the `ansa` command and the MCP server both do to the tree: one call to
 * the REST API the browser uses, and the text echoed back. Each action is
 * decided here once; cli.ts and index.ts only read their arguments.
 */

import { execFileSync } from 'node:child_process'
import { byId, childrenOf, MAX_TEXT_LENGTH, progressOf, type Node, type NodeId, type Tree } from '../../shared/tree.ts'

const BASE = process.env.ANSA_API ?? 'https://ansa.id3arium.workers.dev'

/**
 * Whose tree the command and the MCP server edit.
 *
 * Both run on one person's machine, so they act as that one
 * user — there's no session to derive it from.
 *
 * Two ways to say who that is. `ANSA_TOKEN` is the real one: a long-lived
 * bearer token the worker maps to a Clerk user id, which is what reaches the
 * same tree the browser and the phone see. `ANSA_USER` is the dev stub's
 * header, which only a local server with ANSA_DEV_AUTH=1 will honour — a
 * deployed worker ignores it, by design.
 */
const TOKEN = process.env.ANSA_TOKEN || keychainToken()
const USER = process.env.ANSA_USER ?? 'dev'

/**
 * The token from the macOS Keychain, or empty if it isn't there.
 *
 * Same arrangement build.sh uses for the Clerk keys, and for the same reason:
 * this repo keeps secrets in the Keychain rather than in files, and an MCP
 * client config is a file. Without this the token's only home would be a
 * plaintext `env` block in claude_desktop_config.json.
 *
 * An env var wins when set, so a Linux machine, CI, or a container passes the
 * token the ordinary way and never reaches this.
 *
 * Add it with (it prompts, so the value stays out of shell history):
 *   security add-generic-password -a "$USER" -s ansa-mcp-token -w
 */
function keychainToken(): string {
  if (process.platform !== 'darwin') return ''
  try {
    return execFileSync('security', ['find-generic-password', '-s', 'ansa-mcp-token', '-w'], {
      encoding: 'utf8',
      // A missing item exits non-zero and prints to stderr; that is a normal
      // "not configured" answer here, not something to show the user.
      stdio: ['ignore', 'pipe', 'ignore'],
    }).trim()
  } catch {
    return ''
  }
}

/** Call the server; throw a readable error the model can act on. */
async function api(path: string, init?: RequestInit): Promise<{ tree: Tree } & Record<string, unknown>> {
  let res: Response
  try {
    res = await fetch(`${BASE}${path}`, {
      ...init,
      headers: {
        // Only when there's something to declare a type for. A content-type on
        // a bodyless request — every DELETE — is a claim about a body that isn't
        // there; the old Node server rejected it as an empty JSON body before
        // the route ran, which is how remove_task once failed every time. The
        // Worker doesn't check, but the header is still wrong to send.
        ...(init?.body === undefined ? {} : { 'content-type': 'application/json' }),
        'x-ansa-origin': 'mcp',
        // The token when there is one, the stub header otherwise. Never both:
        // sending a header the deployed worker ignores alongside a token that
        // works is how a broken token reads as a working one locally.
        ...(TOKEN ? { authorization: `Bearer ${TOKEN}` } : { 'x-ansa-user': USER }),
        ...init?.headers,
      },
    })
  } catch {
    throw new Error(
      `Can't reach the Ansa server at ${BASE}. If that's a local server, start ` +
        'it with `./build.sh web` in the Ansa repo. If it should be the deployed ' +
        'one, unset ANSA_API to use the default. Then retry.',
    )
  }
  if (res.status === 401) {
    throw new Error(
      TOKEN
        ? 'Ansa rejected the token in ANSA_TOKEN. Check it matches the hash the ' +
          'worker holds: `printf %s "$ANSA_TOKEN" | shasum -a 256` should equal ' +
          'ANSA_MCP_TOKEN_SHA256 there. Re-set it with `wrangler secret put ' +
          'ANSA_MCP_TOKEN_SHA256` if not.'
        : `Not signed in to Ansa at ${BASE}. Set ANSA_TOKEN to the MCP token ` +
          'for your account — see the MCP section of the repo README. (ANSA_USER ' +
          'only works against a local server started with ANSA_DEV_AUTH=1.)',
    )
  }
  if (!res.ok) {
    const body = await res.text().catch(() => '')
    throw new Error(`Ansa API ${res.status} on ${path}: ${body || res.statusText}`)
  }
  return res.json() as Promise<{ tree: Tree } & Record<string, unknown>>
}

/**
 * One outline line for a node, at `depth` levels of indent.
 *
 * The title is rendered on one line, whatever it contains. A title with a line
 * break in it would otherwise print as two outline rows, and the second one
 * could be shaped to look like a real task with a checkbox and an id. The
 * model reads this text as the tree, so a line break is shown as `\n` rather
 * than taken literally.
 */
function renderLine(n: Node, depth: number): string {
  const box = n.done ? '[x]' : '[ ]'
  const fold = n.collapsed ? ' (collapsed)' : ''
  const text = (n.text || '(untitled)').replace(/\r\n|\r|\n/g, '\\n')
  return `${'  '.repeat(depth)}- ${box} ${text}  {${n.id}}${fold}`
}

/**
 * Render the tree as an indented outline with ids and done-state, so the model
 * can see structure and address nodes by id in the same glance.
 *
 * `root` scopes it to one subtree, including the root node itself. Omit it for
 * the whole tree.
 */
function renderOutline(tree: Tree, root: NodeId | null = null): string {
  const lines: string[] = []
  const walk = (parentId: NodeId | null, depth: number) => {
    for (const n of childrenOf(tree, parentId)) {
      lines.push(renderLine(n, depth))
      walk(n.id, depth + 1)
    }
  }
  if (root === null) {
    walk(null, 0)
  } else {
    const node = byId(tree, root)
    if (!node) return `(${root} is no longer in the tree)`
    lines.push(renderLine(node, 0))
    walk(root, 1)
  }
  return lines.length ? lines.join('\n') : '(empty — no tasks yet)'
}

/**
 * Just the top-level projects, one line each, with no children.
 *
 * The echo for a change to the project list itself — a project deleted, or one
 * moved to the top level. Printing every project's full contents to show that
 * the *list* changed is the whole-tree cost this scoping exists to avoid.
 */
function renderProjects(tree: Tree): string {
  const lines = childrenOf(tree, null).map((n) => renderLine(n, 0))
  return lines.length
    ? `${lines.join('\n')}\n\n(Top-level projects only. View the whole outline for the rest.)`
    : '(empty — no tasks yet)'
}

/**
 * What a write tool echoes back: the affected subtree, not the whole outline.
 *
 * The server returns the entire tree on every write — the right call for the
 * browser, which replaces its state wholesale from the WebSocket and so can
 * never be partially updated. A model is a different consumer: re-printing every node
 * after each call spends context, the scarcest thing in the loop, on lines that
 * did not change. `view_tree` is still there when the whole picture is wanted.
 */
function changed(tree: Tree, id: NodeId): string {
  return `${renderOutline(tree, id)}\n\n(Subtree shown. View the whole outline for the rest.)`
}

/**
 * The top-level project a node sits under, or the node itself if it is one.
 *
 * Completion propagates upward — a parent auto-completes once its last child is
 * checked — so echoing only the checked node's own subtree would hide the very
 * rollup `set_done` advertises. The project is the smallest scope that always
 * contains every node whose state can have changed.
 */
function projectOf(tree: Tree, id: NodeId): NodeId {
  let node = byId(tree, id)
  while (node?.parentId) {
    const parent = byId(tree, node.parentId)
    if (!parent) break
    node = parent
  }
  return node?.id ?? id
}

/** A nested outline to create in one call. */
export type SubtreeInput = { text: string; children?: SubtreeInput[] }

export async function viewTree(): Promise<string> {
  const { tree } = await api('/api/tree')
  return renderOutline(tree)
}

export async function addSubtree(parentId: NodeId | null, nodes: SubtreeInput[]): Promise<string> {
  const res = await api('/api/nodes/subtree', {
    method: 'POST',
    body: JSON.stringify({ parentId, nodes }),
  })
  const ids = res.ids as string[]
  const label = parentId ? `Grafted ${ids.length} tasks under ${parentId}` : `Created a new project with ${ids.length} tasks`
  return `${label} (root ${ids[0]}).\n\n${changed(res.tree, ids[0])}`
}

export async function renameTask(id: NodeId, t: string): Promise<string> {
  const { tree } = await api(`/api/nodes/${id}`, {
    method: 'PATCH',
    body: JSON.stringify({ text: t }),
  })
  return `Renamed ${id}.\n\n${changed(tree, id)}`
}

export async function setDone(id: NodeId, done: boolean): Promise<string> {
  const { tree } = await api(`/api/nodes/${id}`, {
    method: 'PATCH',
    body: JSON.stringify({ done }),
  })
  // Scoped to the project, not the node: completion rolls up through every
  // ancestor, and those lines are the point of the call.
  return `Set ${id} ${done ? 'done' : 'not done'}.\n\n${changed(tree, projectOf(tree, id))}`
}

export async function moveTask(id: NodeId, parentId: NodeId | null, index: number): Promise<string> {
  const { tree } = await api(`/api/nodes/${id}/move`, {
    method: 'POST',
    body: JSON.stringify({ parentId, index }),
  })
  // A rejected move is a silent no-op in the tree model — the same tree comes
  // back — so success can't be assumed from the call returning. Check where
  // the node actually landed instead of restating the request. Asking the
  // result rather than re-deriving the rules keeps this honest if they change.
  if (!childrenOf(tree, parentId).some((n) => n.id === id)) {
    return (
      `Did not move ${id}: a task cannot be moved into itself or one of its own ` +
        `descendants. Move it to a parent outside its own subtree, or to the top ` +
        `level.\n\n${changed(tree, projectOf(tree, id))}`
    )
  }
  // Show the destination, which is what confirms the move landed where asked.
  // A move to the top level has no destination subtree, so the whole outline
  // is the only honest scope for it.
  return (
    `Moved ${id}.\n\n${parentId === null ? renderProjects(tree) : changed(tree, parentId)}`
  )
}

export async function toggleCollapsed(id: NodeId): Promise<string> {
  const { tree } = await api(`/api/nodes/${id}/toggle-collapsed`, { method: 'POST' })
  return `Toggled fold on ${id}.\n\n${changed(tree, id)}`
}

export async function removeTask(id: NodeId): Promise<string> {
  // Where the node sat, read before it goes: afterwards there is nothing left
  // to locate it by, and the useful echo is the list it was removed from.
  const { tree: before } = await api('/api/tree')
  const parentId = byId(before, id)?.parentId ?? null
  // To the trash, like a delete in the app: a Claude's mistakes should be as
  // recoverable as a person's.
  const { tree } = await api(`/api/nodes/${id}?trash=1`, { method: 'DELETE' })
  // A deleted project has no surviving parent to show, so fall back to the
  // top-level list — which is exactly what changed in that case.
  return (
    `Moved ${id} and its subtree to the trash.\n\n` +
      (parentId === null ? renderProjects(tree) : changed(tree, parentId))
  )
}

export async function progress(id: NodeId): Promise<string> {
  const { tree } = await api('/api/tree')
  const p = progressOf(tree, id)
  return `${id}: ${p.done}/${p.total} leaves done (${p.pct}%).`
}
