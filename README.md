# MacWidget: AI usage drop

A small macOS app that shows how much of your AI subscription limits you have used, and how much work went to local models. It lives as a soft "drop" on the edge of the screen, above all windows. Hover over the drop and it grows into a panel with one card per source.

What it tracks:

- **Claude** (Claude Code subscription): the 5-hour session limit and the weekly limit.
- **Antigravity**: the 5-hour and weekly limits of each model group (for example "Gemini Models" and "Claude and GPT models").
- **Local models (Ollama)**: how many requests Claude and Antigravity handed to local models, how long the models worked, and how many tokens they processed, for today or the last 7 days.

It reads subscription limits, not API token spending. Both limits come from the official CLIs that are already on your Mac, and reading them costs no tokens.

## Why

Claude and Antigravity both have rolling limits: one that resets every 5 hours and one that resets every week. When you work in several sessions at once, it is easy to hit a limit in the middle of a task. The usual way to check is to type `/usage` in a terminal. This app keeps the numbers one hover away and tints the drop when a limit gets close.

The local models card answers a related question: if your agents hand simple work to local Ollama models to save the subscription, how much work actually goes there?

## What you see

**The drop.** A small shape glued to an edge of the screen. Drag it anywhere and it snaps to the nearest edge; its place is saved between launches. Its color shows the most urgent limit:

| Drop color | Meaning |
|---|---|
| Green | All limits under 75% |
| Orange | A limit at 75% or more |
| Red | A limit at 90% or more |
| Grey | No data yet, or no source could be read |

**The panel.** Hovering over the drop opens the panel; the drop grows into it. Moving the mouse away collapses it back. On a side edge the panel opens downward from the drop and grows upward only when it does not fit. Drag the empty part of the panel header to collapse it into the drop and move it.

**Usage cards (Claude, Antigravity).** Each card has a ring with the used share of a limit, the time until it resets, and a sunken bar that switches between the 5-hour and the weekly limit. Click anywhere on the bar to switch.

**Local models card.** A "Today / 7 days" switch, three tiles (requests, model time, tokens), input and output tokens, a bar that splits requests between Claude and Antigravity, and a status line: whether Ollama runs, which model is in memory and how much memory it takes, and how many calls failed.

**Settings** (the gear in the panel header): refresh interval (2, 5, 10 or 30 minutes, 5 by default), which modules to show and in what order, and launch at login. The sun/moon button switches between the light and the dark theme.

**Right-click menu on the drop:** refresh now, switch theme, move the drop back to its default place, quit.

The interface is in Russian.

## Requirements

- macOS 14 (Sonoma) or later.
- Swift 6 toolchain. The Command Line Tools are enough; full Xcode is not needed. Install them with `xcode-select --install`.
- For the Claude card: [Claude Code](https://docs.anthropic.com/en/docs/claude-code) installed at `~/.local/bin/claude` and signed in with a Claude subscription. With an API key the CLI has no subscription limits to show.
- For the Antigravity card: the Antigravity CLI installed at `~/.local/bin/agy` and signed in.
- For the local models card (optional): [Ollama](https://ollama.com) and MCP bridges that write the usage journal (see [Local models journal](#local-models-journal)).

If a source is missing, its card shows an error and does not affect the drop's color. You can hide that module in the settings.

## Install

1. Clone the repository:

   ```bash
   git clone https://github.com/Miffael/mac-widget-usage-ai.git
   cd mac-widget-usage-ai
   ```

2. Build the app and copy it to `~/Applications`:

   ```bash
   scripts/build-app.sh --install
   ```

   The script builds a release binary, wraps it in `MacWidget.app`, signs it ad hoc for this Mac and replaces an older copy in `~/Applications`. If a copy is running, the script quits it first. Without `--install` the app is only built into `dist/MacWidget.app`.

3. Start it:

   ```bash
   open ~/Applications/MacWidget.app
   ```

   The drop appears on the screen edge. The app has no Dock icon and no menu bar item.

4. To start it at login, open the panel, click the gear and turn on "Запускать при входе" (launch at login).

To update, pull the new code and run `scripts/build-app.sh --install` again. To remove the app, quit it from the right-click menu and delete `~/Applications/MacWidget.app`.

### Check the data without the UI

The binary has a console mode that runs the same refresh as the widget:

```bash
.build/release/MacWidget --dump          # limits of every source as JSON
.build/release/MacWidget --dump --text   # the same as short lines
.build/release/MacWidget --snapshot DIR  # render the drop and the panel to PNG files
.build/release/MacWidget --expanded      # run the widget with the panel open
```

Run `swift build -c release` first if `.build/release/MacWidget` does not exist.

## How it gets the data

**Claude.** The app runs:

```bash
claude -p "/usage" --output-format json --no-session-persistence --strict-mcp-config --setting-sources project
```

`/usage` is a local command of Claude Code: it sends no prompt and spends no tokens. The app runs it from the temporary folder, does not save a session, and does not start your MCP servers. The limits come as text ("Current session: 6% used · … · resets …"), so the app parses that text. If a Claude Code update changes the wording, the card shows "no data" instead of wrong numbers.

**Antigravity.** The app runs `agy usage --json`, which returns JSON with model groups, each with a 5-hour and a weekly bucket (`remaining_fraction`, `reset_time`). Note that `agy` starts the MCP servers from its own config on every run, so one poll can briefly take several hundred MB of memory.

**Refresh schedule.** Every module refreshes on its interval and again when you open the panel if its data is older than a minute. Refreshes run one at a time, never in parallel, so the CLIs do not add up their memory peaks.

**Local models.** The app reads the usage journal (below) and asks Ollama at `http://127.0.0.1:11434/api/ps` (or `$OLLAMA_HOST`) which models are loaded.

## Local models journal

Ollama itself keeps no history of requests and has no metrics endpoint. So the numbers come from a journal that the MCP bridges write after each call to a local model. The bridges are not part of this repository; any tool can write the journal if it follows this format.

- Folder: `~/.local/state/local-llm/`, or `$LOCAL_LLM_USAGE_DIR`.
- One file per month (UTC): `usage-YYYY-MM.jsonl`.
- One JSON object per line:

  ```json
  {"v":1,"ts":"2026-12-17T11:29:02.386Z","client":"claude","tool":"ask","model":"qwen3-coder:30b","prompt_tokens":15,"output_tokens":2,"total_ms":3888,"load_ms":3797,"ok":true}
  ```

| Field | Meaning |
|---|---|
| `ts` | Time of the call, ISO 8601, UTC |
| `client` | Who asked: `claude`, `antigravity` or another name |
| `tool` | The bridge tool that made the call (`ask`, `extract`, `translate`, `image`) |
| `model` | Ollama model name |
| `prompt_tokens`, `output_tokens` | From Ollama's response (`prompt_eval_count`, `eval_count`) |
| `total_ms`, `load_ms` | Total time of the call and the part spent loading the model |
| `ok` | `false` for a failed call; it counts as an error, not as a request |

The journal holds numbers and names only, never prompt or answer text. Lines the app cannot read are skipped. "Tokens" on the card means tokens processed locally. It is an upper bound of what was saved, not an exact saving: the cloud model still reads the local model's answer, and the two use different tokenizers.

## Privacy

- The app has no server and sends nothing anywhere. Its only network request goes to Ollama on this Mac.
- `claude` and `agy` talk to their own services with your existing sign-in. The app reads only their output and stores no credentials.
- The app stores the drop position, theme, refresh interval and module order in its own preferences (`app.macwidget.shell`). It writes no other files.

## Project layout

The app is built as "an app inside an app": a shell (the drop and the panel) hosts a list of independent modules.

| Target | Role |
|---|---|
| `SoftKit` | Design system: palette, soft (neumorphic) surfaces, ring, controls |
| `ModuleKit` | The `WidgetModule` contract and `ModuleHost`, which schedules refreshes |
| `UsageLimitsCore` | CLI runner and parsers for Claude and Antigravity |
| `UsageLimitsModule` | The usage-limits card; one instance per provider |
| `LocalModelsModule` | The local models card: journal reader and Ollama status |
| `DropShell` | The drop, the panel, the window, edge snapping, settings |
| `MacWidget` | The app: wires the shell to the list of modules |

Everything on screen is drawn with vector shapes; the app uses no bitmap images.

### Adding a module

1. Create a target that depends on `ModuleKit` (and `SoftKit` for the look).
2. Write an `@Observable` class that conforms to `WidgetModule`: an `id`, a `title`, a `refreshInterval`, a `level` for the drop's color, `refresh()`, and two views, `makeIcon()` and `makeCard()`.
3. Add one line to `registeredModules()` in `Sources/MacWidget/main.swift`.

The shell does not change: it draws the card frame, schedules refreshes and adds the module to the settings.

## Development

```bash
swift build            # debug build
swift test             # run the tests
swift run MacWidget    # run the widget from the build folder
```

Launch at login works only from the `.app` bundle, not from `swift run`.
