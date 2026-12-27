# Inline suggestions for ttt

A Lua plugin for [ttt issue #760](https://github.com/eugenioenko/ttt/issues/760#issuecomment-7270839315). It shows a single-line suggestion after a short pause in typing. Press **Tab** to insert it as one undoable edit or **Esc** to dismiss it.

Press **Ctrl+Right** to accept the next word or run of punctuation, including any leading spaces. The remainder stays visible so you can accept another segment or press **Tab** to insert the rest. Each acceptance is its own undo step. With no suggestion, **Ctrl+Right** moves by word as usual.

## Try it

Requires ttt 1.14.0 or later for ghost text. Ttt has supported scoped loopback HTTP access since 1.9.0.

1. Run Ollama locally on its default address, `127.0.0.1:11434`.
2. Download the model with `ollama pull qwen2.5-coder:1.5b-base`.
3. In ttt, open the command palette and run **Plugins: Install from URL**. Enter `https://github.com/samarthyadavv/ttt-inline-suggestions` and approve the plugin's permissions.
4. Open a file and start typing. To try a local checkout, run `ttt --plugin ./init.lua path/to/file` from this repository.

The plugin sends up to 2 KiB of text before the cursor and 1 KiB after it to the local Ollama endpoint. It uses one request at a time, leaves the buffer alone until acceptance, and discards replies made stale by edits, cursor movement, dismissal, or tab changes.

When ttt's autocomplete popup and ghost text appear together, **Tab** accepts the ghost text first. Press **Esc**, then **Tab**, to use the popup. The current plugin API dispatches plugin key handlers before autocomplete and does not expose popup visibility.

## If no suggestion appears

1. Run `curl -fsS http://127.0.0.1:11434/api/tags` in a terminal. If the connection fails, start Ollama on the same machine as ttt. If the response lists models but omits `qwen2.5-coder:1.5b-base`, run the pull command above.
2. In a saved Python file, type `def add(a, b):`, press Enter, and type four spaces followed by `return `. Stop typing and leave the cursor there. The plugin waits 300 ms after an edit before requesting a completion. The model may take longer to respond.
3. If you moved the cursor or switched tabs, make another edit to retry. The plugin discards stale replies. It also skips suggestions when the first line of a reply is blank, contains a control character, or exceeds 512 bytes.

## How the context window works

The plugin starts at the cursor and works outwards through at most 12 previous lines and 6 following lines. Newlines count against the byte budgets. If a boundary splits a UTF-8 character, the plugin drops the partial character. A long current line can fill both budgets without a single call to read a neighboring line.

This limits the text assembled into the prompt. The editor still returns each requested line in full, so reading one very long line can still be expensive.

## Roadmap

1. Improve how inline suggestions interact with the autocomplete popup. The plugin API would need a way to detect the open popup or defer to it.
2. Explore multiline suggestions after the editor API can preview ghost text across multiple lines.

## Test

Run `lua5.4 test_context.lua` from the repository root for a fast check with no editor, model or network. It drives the edit handler through stubbed ttt modules and checks the exact prompt and number of neighboring lines read. CI runs this check on pull requests and pushes to main.

Run `python3 test_plugin.py /path/to/ttt`. The tests start a temporary loopback server that returns canned completions. They exercise ghost rendering, full and partial acceptance, Unicode insertion, undo, dismissal, late replies and Tab precedence in a real ttt process.
