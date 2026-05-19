<p align="center">
  <img src="Assets/peek-logo.svg" alt="Peek logo" width="96" height="96">
</p>

<h1 align="center">Peek</h1>

Unofficial native macOS menu bar usage monitor for Codex, written in Swift.

This project is not affiliated with OpenAI.

<p align="center">
  <img src="Assets/peek-preview.svg" alt="Peek menu bar app preview" width="720">
</p>

## What it shows

- Icon-only status item in the macOS menu bar
- Primary-window remaining percentage, progress bar, reset time, and countdown in the menu
- Weekly remaining percentage (when available)
- Weekly reset time and countdown
- Plan type

The app reads data from `codex app-server` by calling:

- `initialize`
- `account/rateLimits/read`
- `account/rateLimits/updated`

## Run

```bash
swift run Peek
```

The app appears as an icon-only item in the macOS menu bar. Click it to see usage percentages, progress bars, and reset times.

To build a normal macOS app bundle:

```bash
./scripts/build-app.sh
open ".build/Peek.app"
```

## Menu

- `Refresh Now`: fetch latest usage
- `Reconnect`: restart the local `codex app-server` connection
- `Open Official Usage`: open `https://chatgpt.com/codex/settings/usage`
- `Quit Peek`: close the menu bar app

The app keeps a local `codex app-server` connection open and updates when Codex emits `account/rateLimits/updated`. It also sends a fallback refresh every 5 minutes.

## Notes

- Requires a working `codex` CLI login.
- If `codex` is not on PATH, set:

```bash
export PEEK_CODEX_BIN=/absolute/path/to/codex
```

## Build

```bash
swift build
```

To install the built app locally:

```bash
ditto ".build/Peek.app" "/Applications/Peek.app"
```
