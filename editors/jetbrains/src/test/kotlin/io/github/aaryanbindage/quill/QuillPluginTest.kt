package io.github.aaryanbindage.quill

import com.intellij.execution.configurations.GeneralCommandLine
import com.intellij.execution.util.ExecUtil
import com.intellij.psi.PsiElement
import com.intellij.psi.TokenType
import com.intellij.psi.util.PsiTreeUtil
import com.intellij.testFramework.fixtures.BasePlatformTestCase
import java.nio.file.Files

class QuillPluginTest : BasePlatformTestCase() {
    private fun tokens(text: String): List<Pair<String, String>> {
        val lexer = QuillLexer()
        lexer.start(text)
        val out = mutableListOf<Pair<String, String>>()
        while (lexer.tokenType != null) {
            if (lexer.tokenType != TokenType.WHITE_SPACE) out += lexer.tokenType.toString() to lexer.tokenText
            lexer.advance()
        }
        return out
    }

    fun testLexer() {
        val t = tokens("class Dog < Animal:\n    static def main(): # hi\n        x: int = 0xFF + 2.5\n        print(\"a\\\"b\", self, null)")
        assertEquals("KEYWORD" to "class", t[0])
        assertEquals("DECLARATION" to "Dog", t[1])
        assertEquals("CLASS_NAME" to "Animal", t[3])
        assertTrue(t.contains("DECLARATION" to "main"))
        assertTrue(t.contains("COMMENT" to "# hi"))
        assertTrue(t.contains("PRIMITIVE" to "int"))
        assertTrue(t.contains("NUMBER" to "0xFF"))
        assertTrue(t.contains("NUMBER" to "2.5"))
        assertTrue(t.contains("STRING" to "\"a\\\"b\""))
        assertTrue(t.contains("SELF" to "self"))
        assertTrue(t.contains("CONSTANT" to "null"))
        assertTrue(t.contains("BUILTIN" to "print"))
    }

    fun testFileTypeAndRunMarker() {
        val file = myFixture.configureByText("main.ql", "class Main:\n    static def main():\n        print(1)\n    def main2(self):\n        pass\n")
        assertEquals(QuillFileType.INSTANCE, file.fileType)
        val leaves = PsiTreeUtil.collectElements(file) { it.firstChild == null }
        val marker = QuillRunLineMarker()
        val marked = leaves.filter { marker.getInfo(it) != null }
        assertEquals(listOf("main"), marked.map(PsiElement::getText))
    }

    fun testBundledCompilerEmitsIr() {
        val compiler = QuillToolchain.compilerFile(null)
        assertNotNull("bundled compiler not found in the plugin", compiler)
        val src = Files.createTempFile("quill", ".ql")
        Files.writeString(src, "class Main:\n    static def main():\n        print(\"hi\")\n")
        val out = ExecUtil.execAndGetOutput(QuillToolchain.quill(null, src.parent, "emit", src.toString()), 60_000)
        assertEquals(out.stderr, 0, out.exitCode)
        assertTrue(out.stdout.contains("define i32 @main()"))
    }

    fun testBundledLanguageServerAnswers() {
        val server = QuillToolchain.serverScript()
        assertNotNull("bundled language server not found", server)
        val cl = GeneralCommandLine(QuillToolchain.python() + server.toString())
            .withEnvironment("QUILL_COMPILER_DIR", QuillToolchain.compilerFile(null)!!.parent.toString())
        val p = cl.createProcess()
        fun send(json: String) { val b = json.toByteArray(); p.outputStream.write("Content-Length: ${b.size}\r\n\r\n".toByteArray()); p.outputStream.write(b); p.outputStream.flush() }
        send("""{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"processId":null,"rootUri":null,"capabilities":{}}}""")
        val header = StringBuilder()
        while (!header.endsWith("\r\n\r\n")) header.append(p.inputStream.read().toChar())
        val len = Regex("Content-Length: *(\\d+)").find(header)!!.groupValues[1].toInt()
        val body = String(p.inputStream.readNBytes(len))
        p.destroy()
        assertTrue(body, body.contains("completionProvider"))
    }
}
