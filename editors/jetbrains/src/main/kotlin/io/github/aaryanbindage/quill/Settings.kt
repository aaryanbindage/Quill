package io.github.aaryanbindage.quill

import com.intellij.openapi.components.PersistentStateComponent
import com.intellij.openapi.components.State
import com.intellij.openapi.components.Storage
import com.intellij.openapi.components.service
import com.intellij.openapi.options.BoundConfigurable
import com.intellij.openapi.ui.DialogPanel
import com.intellij.ui.dsl.builder.COLUMNS_LARGE
import com.intellij.ui.dsl.builder.bindSelected
import com.intellij.ui.dsl.builder.bindText
import com.intellij.ui.dsl.builder.columns
import com.intellij.ui.dsl.builder.panel

@State(name = "QuillSettings", storages = [Storage("quill.xml")])
class QuillSettings : PersistentStateComponent<QuillSettings.Options> {
    class Options {
        var compilerPath: String = ""
        var python: String = ""
        var crossCompiler: String = ""
        var sysroot: String = ""
        var bootMemory: String = "512M"
        var bootGui: Boolean = false
        var lastTarget: String = ""
    }

    private var options = Options()
    override fun getState() = options
    override fun loadState(state: Options) { options = state }

    companion object {
        fun get(): Options = service<QuillSettings>().state
    }
}

class QuillConfigurable : BoundConfigurable("Quill") {
    override fun createPanel(): DialogPanel {
        val o = QuillSettings.get()
        return panel {
            group("Compiler") {
                row("quill.py:") {
                    textField().bindText(o::compilerPath).columns(COLUMNS_LARGE)
                        .comment("Path to quill.py or its folder. Empty: a Quill checkout open as the project, else the compiler bundled with the plugin.")
                }
                row("Python 3:") {
                    textField().bindText(o::python).columns(COLUMNS_LARGE)
                        .comment("Interpreter for the compiler and the language server. Empty: python3, python or py -3 from PATH.")
                }
            }
            group("Cross Compiling") {
                row("Compiler driver:") {
                    textField().bindText(o::crossCompiler).columns(COLUMNS_LARGE)
                        .comment("clang or zig. Empty: zig when it is installed and no sysroot is set, else clang.")
                }
                row("Sysroot:") {
                    textField().bindText(o::sysroot).columns(COLUMNS_LARGE)
                        .comment("The target's C library and headers, for clang cross builds (--sysroot).")
                }
            }
            group("Booting as a Kernel") {
                row("QEMU memory:") { textField().bindText(o::bootMemory) }
                row { checkBox("Show the VGA screen in a window").bindSelected(o::bootGui) }
            }
        }
    }
}
