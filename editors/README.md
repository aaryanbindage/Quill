# Editor support

| Editor | Folder | What it gives you |
|---|---|---|
| Visual Studio Code (and VSCodium, Cursor, Code-OSS) | [vscode/](vscode/) | highlighting, snippets, the language server, Run/Build/Boot CodeLens, cross compile and boot commands |
| JetBrains IDEs (IntelliJ IDEA, PyCharm, CLion, …, 2024.3+) | [jetbrains/](jetbrains/) | highlighting, colour settings, the language server through LSP4IJ, gutter run icons, Tools ▸ Quill actions |

Both use the same language server, `vscode/server/quill_lsp.py`, which imports the compiler
itself. Errors in the editor are exactly what `quill build` reports. Both bundle the compiler
when packaged. To use your own checkout instead, open it as the workspace/project or point the
`compilerPath` setting at it.

The grammar, snippets and language server started out in [Quill IDE](https://github.com/aaryanbindage/Quill-IDE).
