package io.github.aaryanbindage.quill

import com.intellij.execution.configurations.GeneralCommandLine
import com.intellij.execution.configurations.PathEnvironmentVariableUtil
import com.intellij.ide.plugins.PluginManagerCore
import com.intellij.openapi.extensions.PluginId
import com.intellij.openapi.project.Project
import com.intellij.openapi.util.SystemInfo
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.Paths

/** Finds Python, the Quill compiler and the language server, and builds command lines. */
object QuillToolchain {
    const val PLUGIN_ID = "io.github.aaryanbindage.quill"

    private fun pluginDir(): Path? = PluginManagerCore.getPlugin(PluginId.getId(PLUGIN_ID))?.pluginPath

    fun serverScript(): Path? = pluginDir()?.resolve("server")?.resolve("quill_lsp.py")?.takeIf { Files.exists(it) }

    /** quill.py: the setting, else a Quill checkout open as the project, else the bundled copy. */
    fun compilerFile(project: Project?): Path? {
        val configured = QuillSettings.get().compilerPath.trim()
        if (configured.isNotEmpty()) {
            val p = Paths.get(configured.replaceFirst(Regex("^~(?=$|[\\\\/])"), System.getProperty("user.home")))
            val file = if (Files.isDirectory(p)) p.resolve("quill.py") else p
            if (Files.exists(file)) return file
        }
        project?.basePath?.let { base ->
            val p = Paths.get(base, "quill.py")
            if (Files.exists(p) && Files.isDirectory(Paths.get(base, "std"))) return p
        }
        return pluginDir()?.resolve("compiler")?.resolve("quill.py")?.takeIf { Files.exists(it) }
    }

    /** argv prefix that starts Python 3 */
    fun python(): List<String> {
        val configured = QuillSettings.get().python.trim()
        if (configured.isNotEmpty()) return listOf(configured)
        val names = if (SystemInfo.isWindows) listOf("py", "python", "python3") else listOf("python3", "python")
        for (n in names) {
            val found = PathEnvironmentVariableUtil.findInPath(if (SystemInfo.isWindows) "$n.exe" else n) ?: continue
            return if (n == "py") listOf(found.path, "-3") else listOf(found.path)
        }
        return listOf(names.first())
    }

    /** a command line that runs `quill ARGS...` in `dir` */
    fun quill(project: Project?, dir: Path?, vararg args: String): GeneralCommandLine {
        val compiler = compilerFile(project)
        val argv = if (compiler != null) python() + compiler.toString() + args.toList() else listOf("quill") + args.toList()
        return GeneralCommandLine(argv)
            .withParentEnvironmentType(GeneralCommandLine.ParentEnvironmentType.CONSOLE)
            .withCharset(Charsets.UTF_8)
            .also { cl -> dir?.let { cl.withWorkDirectory(it.toFile()) } }
    }
}
