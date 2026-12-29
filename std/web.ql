# bring std.web
#
# Websites written in Quill. Build pages with Element (or the Html shortcuts), add
# them to a Site and call publish(); `quill web build` turns the result into plain
# HTML files in dist/, and `quill web app` bundles them as a desktop app.
#
#   site = new Site("Hello")
#   body = Html.div().cls("card").add(Html.h1("Hello")).add(Html.p("Built with Quill"))
#   site.page("index.html", Html.document("Hello", Html.stylesheet("style.css"), body.render()))
#   site.publish()
#
# Text is always escaped: Html.p("<b>") shows the characters < b >. Use raw() only
# for markup you wrote yourself.

class Element:
    private name: str
    private attrs: str
    private body: str
    private empty: bool

    # an element with this tag name, such as "div"
    def init(self, name: str):
        self.name = name
        self.attrs = ""
        self.body = ""
        # void elements have no closing tag and no children
        self.empty = Html.isVoid(name)

    # an attribute; the value is escaped
    def attr(self, key: str, value: str) -> Element:
        self.attrs = self.attrs + " " + key + "=\"" + Html.escape(value) + "\""
        return self

    # an attribute without a value, such as `disabled` or `defer`
    def flag(self, key: str) -> Element:
        self.attrs = self.attrs + " " + key
        return self

    # set the id attribute; returns the element so calls can be chained
    def id(self, value: str) -> Element:
        return self.attr("id", value)

    # set the class attribute (class is a keyword, hence cls); chainable
    def cls(self, value: str) -> Element:
        return self.attr("class", value)

    # set the style attribute; chainable
    def style(self, value: str) -> Element:
        return self.attr("style", value)

    # escaped text inside the element
    def text(self, s: str) -> Element:
        self.checkBody()
        self.body = self.body + Html.escape(s)
        return self

    # markup inserted as it is: never pass text from users here
    def raw(self, html: str) -> Element:
        self.checkBody()
        self.body = self.body + html
        return self

    # append a child element; chainable
    def add(self, child: Element) -> Element:
        self.checkBody()
        self.body = self.body + child.render()
        return self

    # append each child element in order; chainable
    def addAll(self, children: List[Element]) -> Element:
        for c in children:
            self.add(c)
        return self

    # the element and its children as HTML text
    def render(self) -> str:
        if self.empty:
            return "<" + self.name + self.attrs + ">"
        return "<" + self.name + self.attrs + ">" + self.body + "</" + self.name + ">"

    # the same as render, so print and str work
    def toString(self) -> str:
        return self.render()

    private def checkBody(self):
        if self.empty:
            throw new Error("<" + self.name + "> cannot have content")


class Html:
    # text made safe to put in HTML (& < > " ' are escaped); null gives ""
    static def escape(s: str) -> str:
        if s == null:
            return ""
        return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;").replace("'", "&#39;")

    # whether a tag has no closing tag and no children, like img or br
    static def isVoid(name: str) -> bool:
        voids = ["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr"]
        for v in voids:
            if v == name:
                return true
        return false

    # a new element with any tag name
    static def el(name: str) -> Element:
        return new Element(name)

    # an empty div
    static def div() -> Element:
        return new Element("div")

    # a span holding text (escaped)
    static def span(text: str) -> Element:
        return new Element("span").text(text)

    # an h1 heading holding text (escaped)
    static def h1(text: str) -> Element:
        return new Element("h1").text(text)

    # an h2 heading holding text (escaped)
    static def h2(text: str) -> Element:
        return new Element("h2").text(text)

    # an h3 heading holding text (escaped)
    static def h3(text: str) -> Element:
        return new Element("h3").text(text)

    # a paragraph holding text (escaped)
    static def p(text: str) -> Element:
        return new Element("p").text(text)

    # a link to href with text (escaped)
    static def a(href: str, text: str) -> Element:
        return new Element("a").attr("href", href).text(text)

    # an image with alt text for screen readers
    static def img(src: str, alt: str) -> Element:
        return new Element("img").attr("src", src).attr("alt", alt)

    # a button (type=button) holding text (escaped)
    static def button(text: str) -> Element:
        return new Element("button").attr("type", "button").text(text)

    # inline code holding text (escaped)
    static def code(text: str) -> Element:
        return new Element("code").text(text)

    # a <ul> with one <li> per item
    static def ul(items: List[str]) -> Element:
        list = new Element("ul")
        for item in items:
            list.add(new Element("li").text(item))
        return list

    # a <table> with a header row and one row per entry of rows
    static def table(header: List[str], rows: List[List[str]]) -> Element:
        head = new Element("tr")
        for h in header:
            head.add(new Element("th").text(h))
        t = new Element("table").add(new Element("thead").add(head))
        tbody = new Element("tbody")
        for row in rows:
            tr = new Element("tr")
            for cell in row:
                tr.add(new Element("td").text(cell))
            tbody.add(tr)
        return t.add(tbody)

    # a <link> tag for a CSS file, as HTML text for a page's head
    static def stylesheet(href: str) -> str:
        return new Element("link").attr("rel", "stylesheet").attr("href", href).render()

    # a deferred <script> tag for a JavaScript file, as HTML text
    static def script(src: str) -> str:
        return new Element("script").attr("src", src).flag("defer").render()

    # a whole HTML page: head holds extra markup (stylesheets, scripts), body the content
    static def document(title: str, head: str, body: str) -> str:
        return ("<!DOCTYPE html>\n<html lang=\"en\">\n<head>\n<meta charset=\"utf-8\">\n"
                + "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n"
                + "<title>" + Html.escape(title) + "</title>\n" + head + "\n</head>\n<body>\n"
                + body + "\n</body>\n</html>\n")


class Site:
    name: str
    private paths: List[str]
    private contents: List[str]

    # a site with a name (also used as the desktop app's name)
    def init(self, name: str):
        self.name = name
        self.paths = new List[str]()
        self.contents = new List[str]()

    # an HTML page; path is relative to the site root, such as "index.html" or "blog/first.html"
    def page(self, path: str, html: str):
        self.file(path, html)

    # any other generated file: JSON data, CSS, a sitemap
    def file(self, path: str, content: str):
        if path == null or path.isEmpty() or path.startsWith("/") or path.contains("..") or path.contains("\\"):
            throw new Error("Site: bad path \"" + path + "\": use a relative path such as \"about.html\"")
        for p in self.paths:
            if p == path:
                throw new Error("Site: \"" + path + "\" was added twice")
        self.paths.add(path)
        self.contents.add(content)

    # the number of pages and files added so far
    def size(self) -> int:
        return self.paths.size()

    # hands every file to `quill web build`, which writes them into dist/
    def publish(self):
        print("@@quill-web-site@@ " + self.name)
        for i in range(self.paths.size()):
            c = self.contents.get(i)
            print("@@quill-web-file@@ " + str(len(c)) + " " + self.paths.get(i))
            print(c)
        print("@@quill-web-end@@")
