package io.github.aaryanbindage.quill

import com.intellij.execution.ExecutionException
import com.intellij.execution.RunContentExecutor
import com.intellij.execution.configurations.GeneralCommandLine
import com.intellij.execution.process.KillableColoredProcessHandler
import com.intellij.execution.process.ProcessTerminatedListener
import com.intellij.notification.NotificationGroupManager
import com.intellij.notification.NotificationType
import com.intellij.openapi.actionSystem.ActionUpdateThread
import com.intellij.openapi.actionSystem.AnActionEvent
import com.intellij.openapi.actionSystem.CommonDataKeys
import com.intellij.openapi.fileEditor.FileDocumentManager
import com.intellij.openapi.project.DumbAwareAction
import com.intellij.openapi.project.Project
import com.intellij.openapi.ui.Messages
import com.intellij.openapi.ui.popup.JBPopupFactory
import com.intellij.openapi.util.SystemInfo
import com.intellij.openapi.vfs.VirtualFile
import java.nio.file.Path

/** Runs a command in a tab of the Run tool window, with Rerun and Stop. */
object QuillRunner {
    fun run(project: Project, title: String, make: () -> GeneralCommandLine) {
        val cl = make()
        val handler = try {
            KillableColoredProcessHandler(cl)
        } catch (e: ExecutionException) {
            NotificationGroupManager.getInstance().getNotificationGroup("Quill")
                .createNotification("Could not start ${cl.exePath}", e.message ?: "", NotificationType.ERROR)
                .notify(project)
            return
        }
        ProcessTerminatedListener.attach(handler)
        RunContentExecutor(project, handler)
            .withTitle(title)
            .withActivateToolWindow(true)
            .withRerun { FileDocumentManager.getInstance().saveAllDocuments(); run(project, title, make) }
            .withStop({ handler.destroyProcess() }, { !handler.isProcessTerminated })
            .run()
    }
}

/** An action on the current .ql file. */
abstract class QuillFileAction : DumbAwareAction() {
    override fun getActionUpdateThread() = ActionUpdateThread.BGT

    override fun update(e: AnActionEvent) {
        e.presentation.isEnabledAndVisible = e.project != null && quillFile(e) != null
    }

    override fun actionPerformed(e: AnActionEvent) {
        val project = e.project ?: return
        val file = quillFile(e) ?: return
        FileDocumentManager.getInstance().saveAllDocuments()
        perform(e, project, file, Path.of(file.path))
    }

    abstract fun perform(e: AnActionEvent, project: Project, file: VirtualFile, path: Path)

    protected fun quill(project: Project, title: String, path: Path, vararg args: String) =
        QuillRunner.run(project, title) { QuillToolchain.quill(project, path.parent, *args) }

    private fun quillFile(e: AnActionEvent): VirtualFile? =
        e.getData(CommonDataKeys.VIRTUAL_FILE)?.takeIf { !it.isDirectory && it.extension == "ql" }

    companion object {
        fun stem(path: Path) = path.fileName.toString().removeSuffix(".ql")
        fun output(path: Path, target: String? = null): String {
            val base = path.toString().removeSuffix(".ql")
            return when {
                target == null -> base + if (SystemInfo.isWindows) ".exe" else ""
                target == "x86_64-bare" -> "$base.elf"
                else -> "$base-$target" + if (Regex("windows|mingw").containsMatchIn(target)) ".exe" else ""
            }
        }
        fun crossArgs(target: String): Array<String> {
            val o = QuillSettings.get()
            val args = mutableListOf("--target", target)
            if (target != "x86_64-bare") {
                if (o.crossCompiler.isNotBlank()) args += listOf("--cc", o.crossCompiler.trim())
                if (o.sysroot.isNotBlank()) args += listOf("--sysroot", o.sysroot.trim())
            }
            return args.toTypedArray()
        }
    }
}

class QuillRunAction : QuillFileAction() {
    override fun perform(e: AnActionEvent, project: Project, file: VirtualFile, path: Path) =
        quill(project, stem(path), path, "run", path.toString())
}

class QuillRunCheckedAction : QuillFileAction() {
    override fun perform(e: AnActionEvent, project: Project, file: VirtualFile, path: Path) =
        quill(project, "${stem(path)} (memory check)", path, "run", "--check", path.toString())
}

class QuillBuildAction : QuillFileAction() {
    override fun perform(e: AnActionEvent, project: Project, file: VirtualFile, path: Path) =
        quill(project, "Build ${stem(path)}", path, "build", path.toString(), "-o", output(path))
}

class QuillEmitAction : QuillFileAction() {
    override fun perform(e: AnActionEvent, project: Project, file: VirtualFile, path: Path) =
        quill(project, "LLVM IR: ${stem(path)}", path, "emit", path.toString())
}

class QuillHoodAction : QuillFileAction() {
    override fun perform(e: AnActionEvent, project: Project, file: VirtualFile, path: Path) =
        quill(project, "hood: ${stem(path)}", path, "hood", path.toString())
}

open class QuillBootAction(private val gui: Boolean = false) : QuillFileAction() {
    override fun perform(e: AnActionEvent, project: Project, file: VirtualFile, path: Path) {
        val o = QuillSettings.get()
        val args = mutableListOf("boot", path.toString(), "--memory", o.bootMemory.ifBlank { "512M" })
        if (gui || o.bootGui) args += "--gui"
        quill(project, "Boot ${stem(path)}", path, *args.toTypedArray())
    }
}

class QuillBootGuiAction : QuillBootAction(gui = true)

class QuillBuildForAction : QuillFileAction() {
    private val targets = linkedMapOf(
        "x86_64-bare" to "bootable x86_64 kernel (Multiboot, QEMU, GRUB)",
        "x86_64-linux-gnu" to "Linux x64, glibc",
        "aarch64-linux-gnu" to "Linux ARM64, glibc",
        "x86_64-linux-musl" to "Linux x64, static musl",
        "aarch64-linux-musl" to "Linux ARM64, static musl",
        "riscv64-linux-musl" to "Linux RISC-V 64, static musl",
        "x86_64-windows-gnu" to "Windows x64",
        "aarch64-windows-gnu" to "Windows on ARM",
        "x86_64-apple-macos11" to "macOS Intel",
        "arm64-apple-macos11" to "macOS Apple Silicon",
        OTHER to "type an LLVM target triple",
    )

    override fun perform(e: AnActionEvent, project: Project, file: VirtualFile, path: Path) {
        val last = QuillSettings.get().lastTarget
        val items = targets.keys.toList().sortedBy { if (it == last) 0 else 1 }
        JBPopupFactory.getInstance().createPopupChooserBuilder(items)
            .setTitle("Cross Compile ${file.name} For")
            .setRenderer(com.intellij.ui.SimpleListCellRenderer.create("") { "$it    ${targets[it]}" })
            .setItemChosenCallback { pick ->
                val target = if (pick == OTHER)
                    Messages.showInputDialog(project, "LLVM target triple (64-bit), e.g. powerpc64le-linux-gnu", "Cross Compile", null, last, null)
                else pick
                if (!target.isNullOrBlank()) {
                    QuillSettings.get().lastTarget = target
                    quill(project, "Build ${stem(path)} for $target", path, "build", path.toString(), "-o", output(path, target), *crossArgs(target))
                }
            }
            .createPopup()
            .showInBestPositionFor(e.dataContext)
    }

    companion object { const val OTHER = "Other…" }
}
