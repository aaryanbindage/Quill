package io.github.aaryanbindage.quill

import com.intellij.codeInsight.editorActions.SimpleTokenSetQuoteHandler
import com.intellij.lang.BracePair
import com.intellij.lang.Commenter
import com.intellij.lang.PairedBraceMatcher
import com.intellij.openapi.editor.DefaultLanguageHighlighterColors as D
import com.intellij.openapi.editor.HighlighterColors
import com.intellij.openapi.editor.colors.TextAttributesKey
import com.intellij.openapi.editor.colors.TextAttributesKey.createTextAttributesKey
import com.intellij.openapi.fileTypes.SyntaxHighlighter
import com.intellij.openapi.fileTypes.SyntaxHighlighterBase
import com.intellij.openapi.fileTypes.SyntaxHighlighterFactory
import com.intellij.openapi.options.colors.AttributesDescriptor
import com.intellij.openapi.options.colors.ColorDescriptor
import com.intellij.openapi.options.colors.ColorSettingsPage
import com.intellij.openapi.project.Project
import com.intellij.openapi.vfs.VirtualFile
import com.intellij.psi.TokenType
import com.intellij.psi.tree.IElementType

object QuillColors {
    val KEYWORD = createTextAttributesKey("QUILL_KEYWORD", D.KEYWORD)
    val CONSTANT = createTextAttributesKey("QUILL_CONSTANT", D.KEYWORD)
    val SELF = createTextAttributesKey("QUILL_SELF", D.PREDEFINED_SYMBOL)
    val PRIMITIVE = createTextAttributesKey("QUILL_PRIMITIVE", D.KEYWORD)
    val CLASS_NAME = createTextAttributesKey("QUILL_CLASS_NAME", D.CLASS_REFERENCE)
    val DECLARATION = createTextAttributesKey("QUILL_DECLARATION", D.FUNCTION_DECLARATION)
    val BUILTIN = createTextAttributesKey("QUILL_BUILTIN", D.STATIC_METHOD)
    val IDENTIFIER = createTextAttributesKey("QUILL_IDENTIFIER", D.IDENTIFIER)
    val NUMBER = createTextAttributesKey("QUILL_NUMBER", D.NUMBER)
    val STRING = createTextAttributesKey("QUILL_STRING", D.STRING)
    val COMMENT = createTextAttributesKey("QUILL_COMMENT", D.LINE_COMMENT)
    val OPERATOR = createTextAttributesKey("QUILL_OPERATOR", D.OPERATION_SIGN)
    val BRACES = createTextAttributesKey("QUILL_BRACES", D.PARENTHESES)
    val COMMA = createTextAttributesKey("QUILL_COMMA", D.COMMA)
    val DOT = createTextAttributesKey("QUILL_DOT", D.DOT)
    val BAD = createTextAttributesKey("QUILL_BAD_CHARACTER", HighlighterColors.BAD_CHARACTER)
}

class QuillSyntaxHighlighter : SyntaxHighlighterBase() {
    override fun getHighlightingLexer() = QuillLexer()

    override fun getTokenHighlights(type: IElementType?): Array<TextAttributesKey> = pack(
        when (type) {
            QuillTokens.KEYWORD -> QuillColors.KEYWORD
            QuillTokens.CONSTANT -> QuillColors.CONSTANT
            QuillTokens.SELF -> QuillColors.SELF
            QuillTokens.PRIMITIVE -> QuillColors.PRIMITIVE
            QuillTokens.CLASS_NAME -> QuillColors.CLASS_NAME
            QuillTokens.DECLARATION -> QuillColors.DECLARATION
            QuillTokens.BUILTIN -> QuillColors.BUILTIN
            QuillTokens.IDENTIFIER -> QuillColors.IDENTIFIER
            QuillTokens.NUMBER -> QuillColors.NUMBER
            QuillTokens.STRING -> QuillColors.STRING
            QuillTokens.COMMENT -> QuillColors.COMMENT
            QuillTokens.OPERATOR, QuillTokens.COLON -> QuillColors.OPERATOR
            QuillTokens.LPAREN, QuillTokens.RPAREN, QuillTokens.LBRACKET, QuillTokens.RBRACKET,
            QuillTokens.LBRACE, QuillTokens.RBRACE -> QuillColors.BRACES
            QuillTokens.COMMA -> QuillColors.COMMA
            QuillTokens.DOT -> QuillColors.DOT
            TokenType.BAD_CHARACTER -> QuillColors.BAD
            else -> null
        }
    )
}

class QuillSyntaxHighlighterFactory : SyntaxHighlighterFactory() {
    override fun getSyntaxHighlighter(project: Project?, virtualFile: VirtualFile?): SyntaxHighlighter = QuillSyntaxHighlighter()
}

class QuillCommenter : Commenter {
    override fun getLineCommentPrefix() = "# "
    override fun getBlockCommentPrefix(): String? = null
    override fun getBlockCommentSuffix(): String? = null
    override fun getCommentedBlockCommentPrefix(): String? = null
    override fun getCommentedBlockCommentSuffix(): String? = null
}

class QuillBraceMatcher : PairedBraceMatcher {
    private val pairs = arrayOf(
        BracePair(QuillTokens.LPAREN, QuillTokens.RPAREN, false),
        BracePair(QuillTokens.LBRACKET, QuillTokens.RBRACKET, false),
        BracePair(QuillTokens.LBRACE, QuillTokens.RBRACE, false),
    )
    override fun getPairs() = pairs
    override fun isPairedBracesAllowedBeforeType(lbraceType: IElementType, contextType: IElementType?) = true
    override fun getCodeConstructStart(file: com.intellij.psi.PsiFile?, openingBraceOffset: Int) = openingBraceOffset
}

class QuillQuoteHandler : SimpleTokenSetQuoteHandler(QuillTokens.STRING)

class QuillColorSettingsPage : ColorSettingsPage {
    private val descriptors = arrayOf(
        AttributesDescriptor("Keyword", QuillColors.KEYWORD),
        AttributesDescriptor("true, false, null", QuillColors.CONSTANT),
        AttributesDescriptor("self, super", QuillColors.SELF),
        AttributesDescriptor("Primitive type", QuillColors.PRIMITIVE),
        AttributesDescriptor("Class name", QuillColors.CLASS_NAME),
        AttributesDescriptor("Declared name (after def or class)", QuillColors.DECLARATION),
        AttributesDescriptor("Built-in function", QuillColors.BUILTIN),
        AttributesDescriptor("Identifier", QuillColors.IDENTIFIER),
        AttributesDescriptor("Number", QuillColors.NUMBER),
        AttributesDescriptor("String", QuillColors.STRING),
        AttributesDescriptor("Comment", QuillColors.COMMENT),
        AttributesDescriptor("Operator", QuillColors.OPERATOR),
        AttributesDescriptor("Brackets", QuillColors.BRACES),
        AttributesDescriptor("Comma", QuillColors.COMMA),
        AttributesDescriptor("Dot", QuillColors.DOT),
        AttributesDescriptor("Bad character", QuillColors.BAD),
    )

    override fun getIcon() = QuillIcons.FILE
    override fun getHighlighter() = QuillSyntaxHighlighter()
    override fun getDemoText() = """
        # a tiny Quill program
        bring std.math

        class Animal:
            name: str
            def init(self, name: str):
                self.name = name
            def speak(self) -> str:
                return "..."

        class Dog < Animal:
            def speak(self) -> str:
                return "Woof"

        class Main:
            static def main():
                a: Animal = new Dog("Rex")
                n = 0xFF + 3.5
                if a != null and true:
                    print(a.name, "says", a.speak(), len([1, 2, 3]))
    """.trimIndent()
    override fun getAdditionalHighlightingTagToDescriptorMap(): Map<String, TextAttributesKey>? = null
    override fun getAttributeDescriptors() = descriptors
    override fun getColorDescriptors(): Array<ColorDescriptor> = ColorDescriptor.EMPTY_ARRAY
    override fun getDisplayName() = "Quill"
}
