#  ao3-cli

A fast, native Swift 6 command-line interface for [Archive of Our Own (AO3)](https://archiveofourown.org), powered by [AO3Kit](https://github.com/ata-tr53/AO3Kit).

> **Disclaimer:** `ao3-cli` is an unofficial, independent project and is not affiliated with, endorsed by, or maintained by the Organization for Transformative Works (OTW) or Archive of Our Own.

## Features

- **16 Command Groups**: Inspect, read, search, download, bookmark, comment, manage CSS skins, and author works/chapters straight from your terminal. 
- **Accepts IDs or Full URLs**: Pass numeric IDs/names or paste any AO3 URL—or use `ao3 inspect <url>` to auto-route any link. 
- **Script-Friendly Output**: Clean `stdout` / `stderr` separation, `--format json` for `jq` pipelines, automatic TTY & `NO_COLOR` detection, and `-` stdin/stdout streaming. 
- **Local File Authoring**: Write works, chapters, or site/work CSS skins locally (`.md`, `.txt`, `.html`, `.css`) with optional frontmatter, `--dry-run` previews, and safe-by-default drafts. 
- **macOS Keychain Auth & XDG Config**: Session cookies are encrypted in macOS Keychain (`Security`), and client/cache settings persist in `~/.config/ao3-cli/config.json`. 
- **Shell Completions**: Built-in `zsh`, `bash`, and `fish` completion script generation. 


## Requirements

- macOS 15.0+ 
- Swift 6.4+ 


## Installation

### Build from Source

```bash
git clone https://github.com/ata-tr53/ao3-cli.git
cd ao3-cli
swift build -c release
mkdir -p ~/.local/bin
install -m 755 .build/release/ao3 ~/.local/bin/ao3
```

Make sure `~/.local/bin` is on your `PATH` in `~/.zshrc`:

```bash
export PATH="$PATH:$HOME/.local/bin"
```

### Enable `zsh` Tab-Completion

```bash
mkdir -p ~/.zsh/completions
ao3 --generate-completion-script zsh > ~/.zsh/completions/_ao3
```

Add to `~/.zshrc` and reload your shell (`exec zsh`):

```zsh
fpath=(~/.zsh/completions $fpath)
autoload -Uz compinit && compinit
```

## Quick Start

### Check Status & Inspect Any URL

```bash
ao3 status --latest-incident
ao3 inspect https://archiveofourown.org/works/12345678
```

### Authenticate (Saved in macOS Keychain)

```bash
ao3 auth login
ao3 auth status
ao3 auth logout
```

For scripts, pipe your password safely via `stdin`:

```bash
printf '%s\n' "$AO3_PASSWORD" | ao3 auth login --username myuser --password-stdin
```

### Read, Download & Search Works

```bash
# Show metadata and chapters
ao3 work show 12345678 --chapters

# Read chapter 1 in the terminal
ao3 work read 12345678 --chapter 1

# Download as EPUB (or stream HTML to stdout with -o -)
ao3 work download 12345678 -t epub -o ~/Downloads

# Search with filters and pipe JSON to jq
ao3 search works --fandom "Original Work" --rating teen --complete --sort kudos
ao3 search works --fandom "Original Work" --all --max-pages 3 -f json | jq 'length'
```

### Author Works from Local Files

Create a Markdown or HTML file with optional --- frontmatter:

```markdown
---
title: Starlight Over Istanbul
fandoms: Original Work
rating: teen
warnings: none
categories: gen
tags: Sci-Fi, Short Story
summary: Authored straight from the terminal.
---
The ferry cut across the Bosphorus under a **clear winter sky**.
```

Preview with `--dry-run`, save as a draft (default), or publish with `--publish`:

```bash
ao3 work post story.md --dry-run
ao3 work post story.md
ao3 work update 12345678 story.md
ao3 work add-chapter 12345678 chapter2.md
ao3 work post-draft 12345678
```

### Manage CSS Skins Locally

```bash
ao3 skin list
ao3 skin show 1234 --css-only > theme.css
ao3 skin update 1234 theme.css --title "My Theme"
ao3 skin set 1234
```

### Configure Client & Cache

```bash
ao3 client show
ao3 client set --host gay --cache-limit 25 --cache-ttl 600
ao3 client set --cache-policy public-only --encrypt-cache true
ao3 client cache clear-sensitive
ao3 client cache purge
ao3 client cache clear
```

## Command Reference

| Command | Subcommands | Description |
| :--- | :--- | :--- |
| status | (leaf) | Check OTW/AO3 operational status and latest incident |
| auth | login, logout, status | Manage AO3 login and Keychain session cookies |
| client | show, set, reset, cache clear/clear-sensitive/purge | Configure AO3 mirror host, disk cache privacy/encryption, image limits, and client flags |
| inspect | (leaf) | Dissect any AO3 URL (including comment threads) and route to its show view |
| work | show, read, download, kudos, kudos-list, later, comments, comment, post, update, post-draft, add-chapter, delete, orphan | Read, download, interact with (including guest comments & batch orphan), and author works |
| comment | show, reply, edit, delete, moderate | Inspect, reply to, edit, delete, and moderate AO3 comment threads |
| search | works, tags, people, autocomplete | Search works, tags, people, and autocomplete suggestions |
| user | show, works, series, avatar | View user profiles, works, series, and download avatars |
| tag | show, works, feed | Inspect tags, browse works, and fetch canonical Atom feeds |
| series | show, orphan | Inspect series metadata/works and orphan series |
| collection | show, works, challenges | Inspect collections, works, and open challenges |
| account | inbox, inbox-manage, history, history-delete, history-clear, later, subscriptions, subscribe, unsubscribe, stats, drafts, favorites, favorite-add, favorite-remove, muted, mute, unmute, blocked, block, unblock | Access and manage your personal AO3 dashboard, subscriptions, and moderation lists |
| bookmark | list, search, add, edit, delete | Browse, search, create, update, and delete bookmarks |
| skin | list, show, set, unset, create, update, delete | Manage AO3 site and work CSS skins |
| news | list, show, kudos, kudos-list, comments, comment | Read and interact with AO3 Admin Posts |
| browse | languages, media, fandoms | Browse AO3 languages, media categories, and fandoms |

## Global Options & Conventions

- `-f`, `--format <text|json>`: Switch between styled terminal output and machine-readable JSON (`stdout`).
- `-v`, `--verbose`: Print debug logs to stderr.
- `--no-color`: Disable ANSI styling (also respects `NO_COLOR`, `TERM=dumb`, and non-TTY pipes automatically).
- **Safe Destructive Actions**: Irreversible commands (`delete`, `orphan`, `post-draft`, `history-clear`) prompt for `[y/N]` confirmation interactively and require `--yes` in non-interactive scripts.

## License

MIT — see [LICENSE](LICENSE) for details.
