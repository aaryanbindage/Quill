package io.github.aaryanbindage.quill

import com.intellij.execution.lineMarker.RunLineMarkerContributor
import com.intellij.icons.AllIcons
import com.intellij.openapi.actionSystem.ActionManager
import com.intellij.openapi.actionSystem.AnAction
import com.intellij.psi.PsiElement

/** A Run icon in the gutter next to `static def main`, with Run, Boot and Build for… */
class QuillRunLineMarker : RunLineMarkerContributor() {
    override fun getInfo(element: PsiElement): Info? {
        if (element.node?.elementType != QuillTokens.DECLARATION || element.text != "main") return null
        val doc = element.containingFile?.viewProvider?.document ?: return null
        val line = doc.getLineNumber(element.textOffset)
        val text = doc.getText(com.intellij.openapi.util.TextRange(doc.getLineStartOffset(line), doc.getLineEndOffset(line)))
        if (!Regex("^\\s*static\\s+def\\s+main\\s*\\(").containsMatchIn(text)) return null
        val am = ActionManager.getInstance()
        val bare = Regex("(?m)^\\s*bring\\s+std\\.bare\\b").containsMatchIn(doc.charsSequence)
        val ids = if (bare) listOf("Quill.Boot", "Quill.BootGui", "Quill.BuildFor")
                  else listOf("Quill.Run", "Quill.RunChecked", "Quill.Build", "Quill.BuildFor", "Quill.Boot")
        val actions: Array<AnAction> = ids.mapNotNull { am.getAction(it) }.toTypedArray()
        return Info(AllIcons.RunConfigurations.TestState.Run, actions) { if (bare) "Boot Quill kernel" else "Run Quill program" }
    }
}
