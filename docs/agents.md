# Coding agents

The installer offers each sign-in at the end. To sign in later:

| Tool | Command |
| --- | --- |
| Claude Code | `claude auth login` |
| Claude's MCP servers | `claude mcp login NAME`, or `/mcp` in Claude |
| Codex | `codex login`, or [with a code](#codex) on a server |
| pi | `pi auth login openai-codex` (ChatGPT), `anthropic`, `github-copilot`, ... or an API key such as `ANTHROPIC_API_KEY` |

## Claude Code

- **Plugins**, all on by default: commit-commands, code-review, feature-dev, security-guidance, code-simplifier, claude-md-management, superpowers, context7, frontend-design, playwright, modern-web-guidance, design and vercel-react-best-practices. Language-server plugins are added for the servers found on this machine. A plugin new to this list is offered on the next run.
- **Phone notifications** come from the Claude app, in sessions with Remote Control on. The installer turns them on.
- **No AI co-authors**: Claude Code is set not to add itself, and a global git `commit-msg` hook removes the co-author lines of Claude and Codex. The hook does not run in a repo with its own `core.hooksPath`, and is not installed when you have set a global one. Turning it off unsets `core.hooksPath` only if it is the installer's.
- **Auto mode trusts every repository**, off by default: Claude Code then clones, runs and pushes any Git repository without its check stopping it. That also means code from strangers, so turn it on only where that is acceptable. The installer keeps one entry of `autoMode.environment` in `~/.claude/settings.json` up to date, and turning the item off removes that entry; your other entries and rules stay. `claude auto-mode config` shows the result.
- **MCP servers** of the design plugin that need a sign-in are listed, not asked about.

### My Claude skills

Every plugin of [seanyeh77/agent-skills](https://github.com/seanyeh77/agent-skills), updated automatically. That repo's README says what each one does.

- With all of them on, plugins added later arrive with the updates. Leave one out in the checklist, and a later one is offered on the next run instead.
- On Linux with a systemd user manager, [cck](https://github.com/xian208/cck) is installed too: after an update, idle Claude Code sessions still on the old copy restart and resume their conversation.
- Turning the item off removes cck; the plugins stay.

## pi

A minimal coding agent for many models ([pi.dev](https://pi.dev)), in `~/.local/opt/pi`. It needs Node.js 22.19 or newer.

## Codex

[OpenAI's coding agent](https://developers.openai.com/codex/cli), in `~/.local/opt/codex` (over 400 MB). It reads `AGENTS.md`, not `CLAUDE.md`, and does not get the Claude plugins above.

On a server or over SSH, sign in with a code:

1. In a browser, turn on device code sign-in in [ChatGPT's security settings](https://chatgpt.com/#settings/Security). For a work or school account, ask its admin.
2. Run `codex login --device-auth`, open the link and enter the code.

Without that setting, connect with `ssh -L 1455:localhost:1455 HOST`, run `codex login` there and open its link on your own computer.
