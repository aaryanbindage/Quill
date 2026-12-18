# Websites and desktop apps: `quill web`

Write a website in Quill, preview it with live reload, and bundle it as a desktop app.

```
quill web new mysite     # src/site.ql, src/layout.ql, static/style.css, static/app.js
cd mysite
quill web serve          # http://localhost:8000, rebuilds and reloads on every save
quill web build          # plain HTML in dist/, ready for any static host (GitHub Pages, Netlify)
quill web app            # a desktop app in build/app/
```

## Pages

A site is a Quill program. It builds pages with `std.web`, adds them to a `Site` and calls `publish()`:

```python
bring std.web

class Main:
    static def main():
        site = new Site("Hello")
        body = Html.div().cls("card").add(Html.h1("Hello")).add(Html.p("Built with Quill"))
        site.page("index.html", Html.document("Hello", Html.stylesheet("style.css"), body.render()))
        site.publish()
```

The pages are built when you run `quill web build`, so loops, classes and data all work. The result is plain HTML. Everything in `static/` (CSS, JavaScript, images) is copied into `dist/` unchanged. Interactivity in the browser is ordinary JavaScript in `static/`.

| `std.web` | What it does |
|---|---|
| `Html.el(name)`, `div()`, `p(text)`, `h1`-`h3`, `a(href, text)`, `img(src, alt)`, `span`, `button`, `code` | make an `Element` |
| `Html.ul(items)`, `Html.table(header, rows)` | lists and tables from `List`s |
| `Html.document(title, head, body)` | a whole page |
| `Html.stylesheet(href)`, `Html.script(src)` | `<link>` and `<script defer>` tags |
| `Html.escape(text)` | escape `& < > " '` |
| `element.attr(k, v)`, `id`, `cls`, `style`, `flag(k)` | attributes (values are escaped) |
| `element.text(s)`, `add(child)`, `addAll(children)`, `raw(html)` | content; `raw` is not escaped |
| `site.page(path, html)`, `site.file(path, text)` | add a page or any other file (JSON, CSS) |

Text is always escaped. Use `raw()` only for markup you wrote yourself.

## Desktop apps

`quill web app` bundles the site for the platform it runs on, or for `--target mac|windows|linux`:

| Target | Result |
|---|---|
| `mac` | `Name.app` with a native WebKit window and menus, a universal binary (Apple Silicon and Intel), plus a zip. Needs clang (Xcode command line tools). |
| `windows` | a folder with `Name.exe` and the site, plus a zip. The exe opens the site in a Microsoft Edge app window (Edge ships with Windows 10 and 11). Built with MinGW gcc on Windows, or `x86_64-w64-mingw32-gcc` elsewhere. |
| `linux` | a folder with a launcher script and a `.desktop` file, plus a `.tar.gz`. Uses Chromium, Chrome, Edge or Brave in app mode, else the default browser. |

Options: `--name`, `--id` (bundle identifier, default `dev.quill.<name>`), `--version` (default: the project's), `--icon` (a square PNG; `static/icon.png` is used if present), `--size 1100x750`, `-o`.

In the app, links to other websites open in the browser. The site's own pages stay in the window.

## Limits

- Sites are static: Quill runs when the site is built, not when someone visits it. There is no server-side Quill yet.
- The macOS app is signed ad hoc, not notarized. Other people's Macs may ask them to right-click > Open the first time.
- The Windows launcher has not been tested on Windows yet.
