package io.github.aaryanbindage.quill

import com.intellij.lang.Language
import com.intellij.openapi.fileTypes.LanguageFileType
import com.intellij.openapi.util.IconLoader
import javax.swing.Icon

object QuillLanguage : Language("Quill") {
    private fun readResolve(): Any = QuillLanguage
    override fun getDisplayName() = "Quill"
}

object QuillIcons {
    @JvmField
    val FILE: Icon = IconLoader.getIcon("/icons/quill.svg", QuillIcons::class.java)
}

class QuillFileType private constructor() : LanguageFileType(QuillLanguage) {
    override fun getName() = "Quill"
    override fun getDescription() = "Quill source file"
    override fun getDefaultExtension() = "ql"
    override fun getIcon(): Icon = QuillIcons.FILE

    companion object {
        @JvmField
        val INSTANCE = QuillFileType()
    }
}
