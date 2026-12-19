package io.github.aaryanbindage.quill

import com.intellij.execution.configurations.GeneralCommandLine
import com.intellij.openapi.project.Project
import com.redhat.devtools.lsp4ij.LanguageServerFactory
import com.redhat.devtools.lsp4ij.server.OSProcessStreamConnectionProvider
import com.redhat.devtools.lsp4ij.server.StreamConnectionProvider

class QuillLanguageServerFactory : LanguageServerFactory {
    override fun createConnectionProvider(project: Project): StreamConnectionProvider = QuillLanguageServer(project)
}

/** quill_lsp.py over stdio, importing the same compiler the actions run. */
class QuillLanguageServer(project: Project) : OSProcessStreamConnectionProvider() {
    init {
        val server = QuillToolchain.serverScript()
            ?: throw IllegalStateException("the Quill plugin is missing server/quill_lsp.py; reinstall it")
        val cl = GeneralCommandLine(QuillToolchain.python() + server.toString())
            .withParentEnvironmentType(GeneralCommandLine.ParentEnvironmentType.CONSOLE)
            .withCharset(Charsets.UTF_8)
        QuillToolchain.compilerFile(project)?.parent?.let { cl.withEnvironment("QUILL_COMPILER_DIR", it.toString()) }
        super.setCommandLine(cl)
    }
}
