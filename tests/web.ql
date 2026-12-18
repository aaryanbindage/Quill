# std.web: elements, escaping and the site output that `quill web build` reads
bring std.web

class Main:
    static def check(name: str, ok: bool):
        if not ok:
            throw new Error("FAIL " + name)
        print("ok  ", name)

    static def main():
        base: int = heap_live()
        Main.check("escape", Html.escape("<a href=\"x\">&'") == "&lt;a href=&quot;x&quot;&gt;&amp;&#39;")
        Main.check("element", Html.div().cls("c").text("a<b").render() == "<div class=\"c\">a&lt;b</div>")
        Main.check("void element", Html.img("p.png", "x").render() == "<img src=\"p.png\" alt=\"x\">")
        Main.check("list", Html.ul(["a", "b"]).render() == "<ul><li>a</li><li>b</li></ul>")
        Main.check("raw", Html.el("p").raw("<b>hi</b>").render() == "<p><b>hi</b></p>")
        msg = ""
        try:
            Html.img("p.png", "x").text("no")
        catch Error as e:
            msg = e.message
        Main.check("void elements refuse content", msg == "<img> cannot have content")

        site = new Site("Test")
        site.page("index.html", Html.document("T", "", "<p>x</p>"))
        site.file("data/a.json", "{}")
        msg = ""
        try:
            site.file("../x", "no")
        catch Error as e:
            msg = e.message
        Main.check("paths outside the site are refused", msg.startsWith("Site: bad path"))
        msg = ""
        try:
            site.page("index.html", "again")
        catch Error as e:
            msg = e.message
        Main.check("duplicate pages are refused", msg.contains("added twice"))
        Main.check("size", site.size() == 2)
        site = null
        msg = null
        Main.check("no leaks", heap_live() - base == 0)
