# .qlrc settings

`quill` reads settings from a `.qlrc` file. It uses the nearest one in the current folder
or a parent folder (so a project can have its own), or else `~/.qlrc` in your home folder.
Only that one file is read. Settings it leaves out keep their defaults.

Each line is `key = value`. A `#` at the start of a line or after a space starts a comment;
values may be quoted.

```ini
# ~/.qlrc
help_note = off
opt_level = 2
check = on              # catch leaks and bad memory use while learning
error_context = on
timing = on
```

To get started, run `quill config --init`. It writes a `.qlrc` in this folder with every
setting commented out; `quill config --init global` writes `~/.qlrc` instead. Run
`quill config` to see the settings in effect and which file they came from. It also warns
about misspelt keys and suggests the right one. `quill config timing check` prints just
those values.

A flag on the command line always wins over the `.qlrc`. The on/off options have a `--no-`
form for this, such as `--no-check`, `--no-keep-ll`, `--no-gui` and `--no-open`. There is also
`--sanitize none`, and `quill ts --ts` turns off `ts_lang = js`.

## Help note

| Key | Values | Default | What it does |
| --- | --- | --- | --- |
| `help_note` | on, off | on | End each command with "Need help? Learn Quill step by step at …". |
| `help_url` | a URL | [LearnQuill](https://aaryanbindage.github.io/LearnQuill/) | The page the note points to, for example your team's own docs. |

The note goes to stderr, and only when stderr is a terminal. Piped output, scripts,
editors and test runs never see it.

## Building

| Key | Values | Default | What it does |
| --- | --- | --- | --- |
| `opt_level` | 0, 1, 2, 3 | 1 | The optimization level for `run`, `build`, `emit`, `boot` and `hood` when `-O` is not given. |
| `check` | on, off | off | Build with Quill's memory checker, as if `--check` were given (`run`, `build`, `boot`). |
| `sanitize` | none, address, thread | none | Build with a sanitizer, as if `--sanitize` were given (`run`, `build`). |
| `build_dir` | a folder | (none) | Where `quill build` writes when `-o` is not given. A relative path is relative to the `.qlrc`'s folder. |
| `keep_ll` | on, off | off | Keep the LLVM IR (`.ll`) next to what `quill build` writes. |
| `target` | an LLVM triple | (host) | The cross compile target for `quill build`, such as `aarch64-linux-gnu` (see [cross.md](cross.md)). |
| `quiet` | on, off | off | Leave out the `built …` line after `quill build`. |
| `timing` | on, off | off | Print `note: compiled main.ql in 0.19 s`. |
| `native_note` | on, off | on | Warn when native C/C++ code is linked in (see [native.md](native.md)). `QUILL_QUIET_NATIVE=1` still works too. |

## Running

| Key | Values | Default | What it does |
| --- | --- | --- | --- |
| `clear` | on, off | off | Clear the terminal before `quill run` starts the program (only when output is a terminal). |
| `exit_code` | on, off | off | After `quill run`, say so when the program exits with a nonzero code. |

## Errors

| Key | Values | Default | What it does |
| --- | --- | --- | --- |
| `color` | auto, always, never | auto | Colour errors and notes. With auto, colour is used only in a terminal, and never when `NO_COLOR` is set. |
| `error_context` | auto, on, off | auto | Show the offending source line under a compile error. With auto, it is shown only in a terminal. |
| `paths` | given, relative, absolute | given | How file paths in errors are written: as you typed them, relative to the current folder, or in full. |

```
bad.ql:3: error: cannot use str as int (initializer)
    3 |         x: int = "no"
```

## Other commands

| Key | Values | Default | What it does |
| --- | --- | --- | --- |
| `boot_memory` | a size such as 1G | 512M | RAM for `quill boot`'s virtual machine. |
| `boot_gui` | on, off | off | `quill boot` shows the VGA screen in a window. |
| `ts_lang` | ts, js | ts | What `quill ts` writes: TypeScript or JavaScript. |
| `node` | a command | node | The Node.js command for `quill ts --run`. |
| `web_port` | a number | 8000 | The port for `quill web serve`. |
| `web_open` | on, off | off | `quill web serve` opens the site in the browser. |
| `offline` | on, off | off | Package commands (`install`, `update`, `add`) use only what is already downloaded, like `QUILL_OFFLINE=1`. |

## For tools and scripts

A mistake in a `.qlrc`, such as a bad value or a line without `=`, stops `quill` with
exit code 2 and names the file and line. To use one particular file, set `QUILL_RC=path`.
To ignore every `.qlrc`, set `QUILL_RC=none`. The test suite and the next-quill and
vite-plugin-quill build plugins use `QUILL_RC=none`, so your personal settings never change
what they produce.
