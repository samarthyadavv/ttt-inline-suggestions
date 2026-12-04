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

## Roadmap

1. Improve how inline suggestions interact with the autocomplete popup. The plugin API would need a way to detect the open popup or defer to it.
2. Explore multiline suggestions after the editor API can preview ghost text across multiple lines.

## Test

Run `python3 test_plugin.py /path/to/ttt`. The tests start a temporary loopback server that returns canned completions. They exercise ghost rendering, full and partial acceptance, Unicode insertion, undo, dismissal, late replies, and Tab precedence in a real ttt process.
