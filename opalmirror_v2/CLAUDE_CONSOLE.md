# In-game Claude console

Press **F2** while playing from the Godot editor to open a chat with Claude without leaving the game.
You can report a bug, ask questions about the code, look things up in Jira, or ask Claude to fix
something and see the fix in the running game.

It uses **Claude Code on your own PC, signed in with your own Claude account**. There's no API key
in the game or the repo, and no Jira token: Jira access comes from the Atlassian connector on your
Claude account. Each tester (Drayton, Noah, anyone else) sets it up once on their own machine, and
their usage counts against their own Claude plan.

The console only turns on when the game is started from the Godot editor (F5 / F6). It is inactive in
exported builds and in the headless QA tools.

---

## One-time setup (each person, on their own PC)

1. **Godot 4.8.** Open `opalmirror_v2/project.godot` in Godot 4.8. Older versions run the console but
   can't capture game output for reports (that needs 4.5+).
2. **Install Claude Code** using the Windows instructions at
   <https://code.claude.com/docs/en/setup>. The native installer puts `claude.exe` in
   `%USERPROFILE%\.local\bin`, which the console finds by itself. An npm install also works.
3. **Sign in once.** Open a terminal (PowerShell), run `claude`, and sign in with **your own**
   Claude account (Pro, Max or a team plan; connectors in Claude Code need a paid plan). Then type
   `/exit`. The game reuses this sign-in, so you never sign in from inside the game.
4. **Connect Jira (optional but recommended).** On claude.ai go to
   [Settings → Connectors](https://claude.ai/customize/connectors) and connect **Atlassian**, signing
   in with your own Atlassian account that can see the **KAN** project. Claude Code picks up claude.ai
   connectors automatically. To check it, run `claude mcp list` in a terminal: Atlassian should show
   as connected.
5. **Git, for Commit & push.** Have GitHub Desktop (or Git for Windows) signed in to GitHub with an
   account that can push to `nerberfer/godotopalmirror`: the console uses that git and its sign-in.
   Check out **your own branch** (Drayton: `Drayton's-Branch`, Noah: `Noahs-Branch`) before playing;
   the console pushes only the branch that is checked out and refuses `main` and `playtest`. If you
   pushed once from GitHub Desktop, you're set.
6. **Play.** Open the project in Godot, press **F5**, and press **F2** in game.

That's all. Nothing in the repo needs editing per person.

**Noah:** the console and Commit & push reach your branch through `playtest`. Merge `playtest` into
`Noahs-Branch` (GitHub Desktop: Branch → Merge into current branch → playtest); a plain pull won't
bring them. Then do the setup above once. Your pushes from the console go to `Noahs-Branch` only.

### Settings file (only if something isn't found)

The console keeps a small settings file at
`%APPDATA%\Godot\app_userdata\opalmirror v2\claude_console.cfg`:

```ini
[console]
claude_path="C:/Users/you/somewhere/claude.exe"   ; only if claude isn't found automatically
mcp_allow=["mcp__claude_ai_Atlassian"]            ; filled in by the console itself, see below
git_path="C:/somewhere/git.exe"                   ; only if git isn't found automatically
```

You can also set the environment variable `CLAUDE_CONSOLE_CLAUDE_PATH` instead of `claude_path`.

---

## Using it

| | |
|---|---|
| **F2** | open / close the console, a strip across the bottom of the screen (the game pauses while it's open). **Esc** also closes it. |
| **Ask** | default mode. Claude reads the project and can use Jira, but **can't change any file**. |
| **Fix** | Claude may edit project files. Only switch to this when you want a change made. |
| **Send this report** | in the right-hand column, under a preview of the screenshot. On for the first message after each time you open the console: sends the screenshot, the run state (floor, floor seed, class, gear, position, nearest enemies) and the last game output and errors. It turns off after sending; tick it again to resend. |
| **Reload floor** | rebuilds the current floor with the same layout and theme, keeping your run (gear, level, health). Use it after fixes to scenes or level generation. |
| **Undo fix** | puts back the files exactly as they were before Claude's last fix and reloads them. Press it again to undo older fixes. |
| **Commit & push** | commits your changed project text files and pushes them to the branch you have checked out (see below). Asking Claude to `commit and push` does the same. |
| **New chat** | starts a fresh conversation. |
| **Stop** | interrupts Claude. |

While Claude works, the panel's status line shows what it's doing and for how long ("Reading
player.gd... 12s"). You can close the console and keep playing: a small segment joins the right end of the floor
bar, with a hollow gem and the seconds while Claude works (amber after 90 seconds without a word
from Claude: open the console and consider Stop). When the reply is in, the gem fills in green with
"F2" (red if it ended in an error) and stays until you open the console.

Claude never fixes things on its own. In Ask mode it explains what's wrong and suggests switching to
Fix. In Jira it only looks up, creates or comments on issues when you ask it to.

### What shows up live after a fix

When a Fix reply finishes, the console finds every file Claude changed, compile-checks the changed
scripts in a separate headless Godot, and only then reloads them into the running game. The check
takes a few seconds and runs in the background ("Checking the fix..."), so you can keep playing. If any of them
fail to compile, nothing is reloaded and the error is shown (ask Claude to fix it, or press Undo fix).

| Change | Live? |
|---|---|
| Function logic in a `.gd` script | Yes, right away. Nodes keep their current values. |
| Constants and numbers read at runtime (damage, timings, drop rates) | Yes. |
| Shaders (`.gdshader`) | Yes. |
| A new variable in a script | Partly: existing nodes get the type's default (0, null) instead of its initial value. |
| Code in `_ready()`, `_init()` or `@onready` | Only for nodes created after the fix: **Reload floor**. |
| Scenes, resources (`.tscn`, `.tres`), level generation | **Reload floor**. |
| The console's own scripts (`scripts/Dev/`) | Restart the game. Reloading them while they run crashed it (fixed Dec 24 2026). |
| `project.godot`, new assets, autoload changes | Restart the game. Claude is told not to touch these. |
| Exported `.exe` builds | Never: the console is off there. |

Claude ends each fix with `RELOAD: live`, `RELOAD: floor` or `RELOAD: restart`, and the console
highlights the right button.

**Fixes are not committed on their own.** They are ordinary edits in your working copy. If the Godot
editor has a changed script open, it may ask whether to reload it from disk; choose reload.

### Commit & push

Press **Commit & push**, or ask Claude to commit and push. The console (not Claude: Claude has no
shell) lists the changed files, saves their diff for Claude, which writes a one-line commit message,
then commits those files, brings in the latest commits of your branch from GitHub (rebase) and pushes.

- Only project text files go in: scripts and their `.uid`, scenes, resources, shaders, `.json`, `.cfg`,
  `.md`, `.txt`, `.py`. Never `project.godot`, `.import` files, `.godot/` or the reports, so editor churn
  stays out (the console lists what it left out). Assets still go through a normal commit.
- Every changed text file in `opalmirror_v2`, plus the repo's root `CLAUDE.md` and `notes/`, goes in, not only Claude's fixes: the list is shown first.
- It pushes only the branch that is checked out, and refuses on `main` and `playtest`.
- If the rebase clashes or the push fails, the commit stays local: finish it in GitHub Desktop.
- git is found on PATH, in Git for Windows, or inside GitHub Desktop; set `git_path` in the settings
  file if yours is elsewhere. Pushing uses the sign-in GitHub Desktop or Git already has.
- First tested from the console on Dec 17 2026.

---

## Privacy and safety

- Reports (screenshots, state, output) are saved in `opalmirror_v2/.claude_reports/` (git-ignored,
  last 20 kept) so Claude can open the screenshot. They're sent to Claude only with your message.
- Claude runs with a fixed tool list: in Ask mode only Read, Grep and Glob (plus Jira); in Fix mode
  also Edit and Write. It has **no shell**, so it can't run commands, install anything or use git. Commit & push is run by
  the console itself, with a fixed set of git commands (`scripts/Dev/git_push.gd`).
  Anything else is denied automatically (`--permission-mode dontAsk`).
- Claude's instructions for the console are in `tools/claude_console/system_prompt.md`.

---

## Troubleshooting

| Problem | Fix |
|---|---|
| "Claude Code isn't installed, or wasn't found" | Check `claude --version` works in a new terminal. If it does but the game can't find it, set `claude_path` in the settings file above. |
| "not signed in" / authentication error | Run `claude` in a terminal and sign in again. |
| Claude says it can't reach Jira | Check the Atlassian connector on claude.ai and `claude mcp list`. The console allows the usual connector names; if yours differs, the console learns the real name from Claude's tool list on the first message and allows it from the next one (it's saved as `mcp_allow`). You can also add the name there by hand: `mcp__` followed by the server name from `claude mcp list` with spaces and dots turned into `_`. |
| F2 does nothing | The game must be started from the Godot editor. Check the Output panel for errors from `scripts/Dev/claude_console.gd`. |
| Claude never answers a message (the console log shows `>>` and no `<<` lines) | Fixed Dec 17 2026: on Windows, Godot's pipe to Claude Code takes at most 4 KB at a time and longer messages were cut off, so Claude waited forever for the rest. Reports now go in as file paths, and long messages as a file. Keep `ClaudeProcess.MAX_LINE` under 4096. |
| Something seems stuck or broken | Everything Claude Code sends and receives is logged in `%APPDATA%\Godot\app_userdata\opalmirror v2\claude_console.log`. Share the end of that file when reporting a problem with the console. |
| "Fix not applied: ... doesn't compile" | Ask Claude to fix the error (the message box is pre-filled), or press Undo fix. |

---

## For Claude Code: setup checklist

If a person asks you (Claude Code, on their PC) to set this up, check in this order and report what's
missing. Don't edit project files for setup: everything here is per machine.

1. `claude --version` runs (Claude Code installed and on PATH, or note its full path).
2. The person is signed in with their own claude.ai account (`claude -p "hi"` answers).
3. `claude mcp list` shows an Atlassian connector as connected. If not, they connect it at
   claude.ai → Settings → Connectors; it can't be done from the terminal with a token, by design.
4. Godot 4.8 is installed and the project opens without errors.
5. git works for Commit & push: GitHub Desktop or Git for Windows is installed and signed in, and
   `git -C <project> rev-parse --abbrev-ref HEAD` shows the person's own branch. If git lives
   somewhere unusual, set `git_path` in the settings file.
6. If `claude` lives somewhere unusual, write its path to `claude_path` in
   `%APPDATA%\Godot\app_userdata\opalmirror v2\claude_console.cfg` (section `[console]`).

## How it works (for developers)

| File | Role |
|---|---|
| `scripts/Dev/claude_console.gd` | Autoload `ClaudeConsole`: the F2 panel, reports, Ask/Fix modes, undo |
| `scripts/Dev/claude_process.gd` | Runs `claude -p --input-format stream-json --output-format stream-json` and parses its output. Changing mode restarts it with `--resume`, so the conversation continues with a different tool list |
| `scripts/Dev/live_reload.gd` | Snapshots the project's text files before a fix, finds what changed, compile-checks, reloads (`GDScript.reload(true)`), and restores for undo |
| `scripts/Dev/console_logger.gd` | Keeps recent game output and errors (Godot 4.5+ `Logger`) |
| `scripts/Dev/git_push.gd` | Commit & push: picks the files, commits, `pull --rebase`, pushes (on a thread) |
| `scripts/Dev/claude_pip.gd` | The working / replied segment beside the floor bar while the console is closed |
| `tools/claude_console/compile_check.gd` | Headless compile check used before reloading |
| `tools/claude_console/system_prompt.md` | Extra instructions given to Claude in the console |
| `Game.replay_floor()`, `Game.floor_seed` | Rebuild the current floor from its seed (also handy for bug reports) |
