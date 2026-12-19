package io.github.aaryanbindage.quill

import com.intellij.extapi.psi.ASTWrapperPsiElement
import com.intellij.extapi.psi.PsiFileBase
import com.intellij.lang.ASTNode
import com.intellij.lang.ParserDefinition
import com.intellij.lang.PsiBuilder
import com.intellij.lang.PsiParser
import com.intellij.openapi.project.Project
import com.intellij.psi.FileViewProvider
import com.intellij.psi.PsiElement
import com.intellij.psi.tree.IElementType
import com.intellij.psi.tree.IFileElementType
import com.intellij.psi.tree.TokenSet

class QuillFile(viewProvider: FileViewProvider) : PsiFileBase(viewProvider, QuillLanguage) {
    override fun getFileType() = QuillFileType.INSTANCE
    override fun toString() = "Quill file"
}

/**
 * A flat tree: the file and its tokens. Structure, types and errors come from the Quill
 * language server (the compiler's own front end), so the IDE only needs tokens here.
 */
class QuillParserDefinition : ParserDefinition {
    override fun createLexer(project: Project?) = QuillLexer()
    override fun createParser(project: Project?) = PsiParser { root: IElementType, builder: PsiBuilder ->
        val file = builder.mark()
        while (!builder.eof()) builder.advanceLexer()
        file.done(root)
        builder.treeBuilt
    }
    override fun getFileNodeType() = FILE
    override fun getCommentTokens(): TokenSet = QuillTokens.COMMENTS
    override fun getStringLiteralElements(): TokenSet = QuillTokens.STRINGS
    override fun getWhitespaceTokens(): TokenSet = QuillTokens.WHITESPACE
    override fun createElement(node: ASTNode): PsiElement = ASTWrapperPsiElement(node)
    override fun createFile(viewProvider: FileViewProvider) = QuillFile(viewProvider)

    companion object {
        val FILE = IFileElementType(QuillLanguage)
    }
}
