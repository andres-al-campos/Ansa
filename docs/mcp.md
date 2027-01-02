# Connecting Claude

An agent that can run commands, such as Claude Code, needs only the `ansa`
command. `./build.sh` links it into `~/.local/bin`; `ansa help` lists what it
does. It reaches the same tree with the same `ANSA_API` and token as the MCP
server below, so the setup under "Giving it access to your real tree" covers
both.

## The MCP server, for apps that can't run commands

Point an MCP client at it with a stdio command:

```json
{
  "mcpServers": {
    "ansa": {
      "command": "npx",
      "args": ["tsx", "mcp/src/index.ts"],
      "cwd": "/absolute/path/to/Ansa"
    }
  }
}
```

The MCP talks to an API over HTTP, set with `ANSA_API`. It defaults to the
deployed worker, so with a token set (below) it edits your real tree with no
further configuration. Point it at `http://127.0.0.1:8787` for `./build.sh web`. Tools: `view_tree`,
`add_subtree`, `rename_task`, `set_done`, `move_task`, `toggle_collapsed`,
`remove_task`, `progress`.

`add_subtree` is the one creation tool: hand it a nested `{ text, children? }`
outline and it creates the whole thing — parents, children, grandchildren — in
a single call. A single task is just one node with no children. Pass a
`parentId` to graft under an existing task; omit it to start a new project (one
top-level node, the rest under its children).

### Giving it access to your real tree

A stdio MCP server has no browser, so it cannot sign in to Clerk. Instead the
worker holds the hash of one long-lived bearer token and the user id it stands
for, and accepts that token as a third credential alongside a Clerk session.

Generate a token and register its hash — the token itself never leaves your
machine, and the worker only ever sees the digest:

```bash
export ANSA_TOKEN="$(openssl rand -hex 32)"
printf %s "$ANSA_TOKEN" | shasum -a 256 | cut -d' ' -f1 | npx wrangler secret put ANSA_MCP_TOKEN_SHA256
```

Then tell the worker which account it acts as. This is your Clerk user id — the
`user_xxx` string on your account in the Clerk dashboard under Users — and it is
the same id a browser session resolves to, which is what makes the MCP server
reach the tree you already have rather than an empty one of its own. A user id
authenticates nothing on its own, but it is one person's account, so it goes in
the secret store rather than the public `wrangler.jsonc`:

```bash
npx wrangler secret put ANSA_MCP_USER
```

`./build.sh deploy` warns when either half is missing from the store.

Then keep the token where the MCP server can find it. It reads `ANSA_TOKEN`
from the environment first, and falls back to the macOS Keychain — which is
where it belongs on this machine, since an MCP client config is a file and this
repo keeps secrets out of files:

```bash
security add-generic-password -a "$USER" -s ansa-mcp-token -w
```

It prompts for the value, so the token stays out of shell history. Nothing else
to configure: the MCP client launches the server, and the server finds it.

The environment still wins where a Keychain doesn't exist — CI, a container, a
Linux box — so those pass `ANSA_TOKEN` the ordinary way.

Three properties worth knowing, each with a test in `worker/src/auth.test.ts`:

- **Header only.** The token is never read from a query string, unlike the
  short-lived Clerk token a WebSocket handshake passes there. A lasting
  credential in a URL ends up in access logs and history.
- **Both halves or nothing.** A hash without a user id, or a user id without a
  hash, authenticates no one.
- **Clerk must be configured.** The token cannot be what makes an otherwise
  unauthenticated worker answer, so a deployment that loses its Clerk key fails
  loudly for every client instead of quietly serving only this one.

To rotate, re-run the `openssl rand` command above. The old token stops working
the moment the new hash lands.
