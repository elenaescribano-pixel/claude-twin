<div align="center">

  <img src="assets/banner.svg" alt="claude-twin banner" width="100%" />

# 👯 claude-twin

**Two Claude accounts, signed in at the same time, on one Mac.**

A single script that builds a second, fully isolated copy of Claude Desktop,
with its own name, icon colour, sign-in, history and folder access.

[![CI](https://github.com/elenaescribano-pixel/claude-twin/actions/workflows/ci.yml/badge.svg)](https://github.com/elenaescribano-pixel/claude-twin/actions/workflows/ci.yml)
![macOS](https://img.shields.io/badge/macOS-13%2B-black?logo=apple)
![Bash](https://img.shields.io/badge/bash-3.2%2B-4EAA25?logo=gnubash&logoColor=white)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![made for: macOS](https://img.shields.io/badge/made%20for-macOS-F97316?style=flat&labelColor=FFF3E6&color=F97316)

**English** · [Español](README.es.md)

</div>

---

```text
$ ./claude-twin.sh create --name "Claude Work" --color teal

Claude  →  Claude Work  (Claude 18.57950.2)

[1/6] Preparing
[2/6] Copying Claude.app
[3/6] Pointing it at its own data folder
      ~/Library/Application Support/Claude-Work
[4/6] Giving it its own name and icon
      teal icon
[5/6] Re-signing inside-out (this takes a minute)
      35 binaries
[6/6] Registering with macOS

✔ Claude Work is ready  (/Applications/Claude Work.app)
```

## Why

Claude Desktop has no account switcher. Signing in to another account signs
you out of the first one. If you have a personal account and a work account,
you end up logging in and out all day.

claude-twin gives you two separate apps, **Claude** and **Claude Work**. Each
one stays signed in to its own account, and you switch with ⌘Tab like any other
app.

## Quick start

```bash
curl -fsSLO https://raw.githubusercontent.com/elenaescribano-pixel/claude-twin/main/claude-twin.sh
chmod +x claude-twin.sh
./claude-twin.sh create
```

Then open **Claude Work** from Spotlight and sign in with your other account.

> [!TIP]
> If the browser sends the sign-in back to the wrong app, quit the original
> Claude (⌘Q) while you sign in. Afterwards both can stay open.

> [!NOTE]
> The script modifies an app bundle and re-signs it, so read it before you run
> it. It is a single file of plain bash.

## Commands

| Command | What it does |
| --- | --- |
| `create` | Builds the twin next to `Claude.app` |
| `update` | Rebuilds it from the current Claude (run this after Claude updates). Your sign-in, history and icon are kept |
| `status` | Lists your twins and tells you if any is out of date |
| `uninstall` | Moves the twin to the Trash. Add `--purge` to trash its data too |

| Option | Default | |
| --- | --- | --- |
| `--name "…"` | `Claude Work` | App name. Create as many twins as you like |
| `--color …` | `teal` | `teal` `blue` `purple` `green` `pink`, or a hue rotation in radians |
| `--icon file.icns` | | Use your own icon |
| `--no-icon` | | Keep the original orange icon |
| `--no-open` | | Don't open the app when finished |

```bash
./claude-twin.sh create --name "Claude Personal" --color purple
./claude-twin.sh update --name "Claude Personal"
./claude-twin.sh status
```

## How it works

```mermaid
flowchart LR
    A["Claude.app<br/><i>original</i>"] -->|copy| B["Claude Work.app"]
    B --> C["Wrap the executable<br/>--user-data-dir=…/Claude-Work"]
    C --> D["New display name, bundle id<br/>and tinted icon"]
    D --> E["Re-sign inside-out<br/>keeping entitlements"]
    E --> F["✔ Separate app,<br/>separate account"]
```

1. **Copy.** `Claude.app` is duplicated as `Claude Work.app`. The original is never modified.
2. **Own data folder.** The real executable is renamed to `Claude.real` and replaced by a tiny launcher that always passes Electron's `--user-data-dir` flag. Sign-in, history, settings and MCP config live in `~/Library/Application Support/Claude-Work`, which stays separate from the original's data.
3. **Own identity.** A new `CFBundleIdentifier` and display name make macOS treat it as a separate app, with its own Dock icon and notifications. The icon is the original one, hue-shifted with Core Image.
4. **Re-sign.** Editing the bundle breaks Apple's signature. Every binary is re-signed ad-hoc from the deepest one outwards, and each binary keeps its original entitlements.

## What this fixes vs. the usual guides

Most guides for this ([like this one](https://github.com/MelkonTech/two-claude-accounts-mac)) get you most of
the way, but leave two problems that took some debugging to find:

| Problem | Cause | Fix in claude-twin |
| --- | --- | --- |
| 💥 App crashes on launch with `FATAL: Unable to find helper app` | Renaming `CFBundleName` makes Electron look for `Claude Work Helper.app`, which doesn't exist | Only the display name changes, and `CFBundleName` stays `Claude` |
| 📁 Can't open folders or use Cowork in the copy | Ad-hoc re-signing drops all entitlements, including `com.apple.security.virtualization`, which the folder sandbox VM needs. The log says `VM-support probe: entitlement_missing` | Each binary is re-signed with its **own** entitlements. Only the four that require Anthropic's Apple team ID are removed |

It also avoids `codesign --deep`, which Apple deprecated for signing and which
breaks Claude's nested helper apps.

## Good to know

- **Updates.** Claude's auto-updater only updates the original app. After each update, run `./claude-twin.sh update`, and `status` tells you when one is due.
- **Keychain features.** Entitlements tied to Anthropic's team ID (keychain groups, passkeys/webauthn, associated domains) can't be kept in an ad-hoc signed app. The twin works without them, but a few hardware-key features may not.
- **Permissions.** macOS treats the twin as a separate app, so the first time it touches Desktop, Documents or Downloads it asks again. Click *Allow*.
- **Claude Code CLI.** The terminal tool doesn't need any of this. Point each account at its own config folder:
  ```bash
  alias claude-work='CLAUDE_CONFIG_DIR=~/.claude-work claude'
  ```

## Uninstall

```bash
./claude-twin.sh uninstall --name "Claude Work"          # keeps its data
./claude-twin.sh uninstall --name "Claude Work" --purge  # trashes its data too
```

Everything goes to the Trash, so nothing is deleted until you empty it.

## Credits

Built on the approach described by [Melkon Hovhannisyan](https://github.com/MelkonTech/two-claude-accounts-mac),
with the crash and folder-access fixes above.

## Disclaimer

This is an unofficial community tool. It is not affiliated with, endorsed by
or supported by Anthropic. "Claude" is a trademark of Anthropic. It changes a
copy of an app on your own machine and never touches the original. Use it at
your own risk.

<div align="center"><sub>MIT © Elena Escribano Arranz</sub></div>
