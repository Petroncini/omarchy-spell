# Spell

An [Omarchy](https://omarchy.org) shell plugin: say what you want in plain language, and your default AI agent writes the shell command.

1. In any terminal, press your Spell hotkey.
2. Type a request: *move the new downloaded files into the documents folder*.
3. Press **Enter**. A few seconds later the command appears, and you can edit it.
4. Press **Enter** again to paste it onto the terminal's prompt. **Spell never runs anything**: you read it, then press Enter in the terminal yourself.

Spell reads the focused terminal's working directory and your `$SHELL`, so relative paths and syntax fit where you are. It works in any terminal and any shell, with no shell config changes.

## Install

```bash
omarchy plugin add https://github.com/Petroncini/omarchy-spell --enable
```

Then bind a key in `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + CTRL + G", "Spell", { panel = "caiop.spell" })
```

or run `omarchy-shell shell toggle caiop.spell` from anything else.

## Agents

Spell uses the agent set with `omarchy default agent`, in headless mode with every tool turned off: it can only answer with text.

| Agent | How it runs |
|---|---|
| `claude` | `claude -p --model haiku` (set `SPELL_CLAUDE_MODEL` to change it) |
| `codex` | `codex exec -s read-only` |
| `pi` | `pi -p --no-tools` |

If your default agent isn't one of these, Spell uses the first of them that is installed.

## Keys

| Where | Enter | Esc |
|---|---|---|
| Request | write the command | close |
| Command | paste into the terminal | back to the request |
| Error | try again | back to the request |

## Privacy

Your request, the working directory path and your home path are sent to the agent's provider. Nothing else from your system is.
