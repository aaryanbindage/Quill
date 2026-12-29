# .qlrc settings

`quill` reads settings from a `.qlrc` file: the nearest one in the current folder or
a parent folder, or else `~/.qlrc` in your home folder. Each line is `key = value`;
`#` starts a comment.

| Key | Default | What it does |
| --- | --- | --- |
| `help_note` | `on` | At the end of every command, `quill` prints a short pointer to [LearnQuill](https://aaryanbindage.github.io/LearnQuill/). Set `off` to hide it. |
| `help_url` | LearnQuill | The page the note points to, for example your team's own docs. |

```ini
# ~/.qlrc
help_note = off
```

The note goes to stderr and only when stderr is a terminal, so piped output, scripts,
editors and test runs never see it. It is dimmed unless `NO_COLOR` is set.
