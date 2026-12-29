package io.github.aaryanbindage.quill

import com.intellij.lexer.LexerBase
import com.intellij.psi.TokenType
import com.intellij.psi.tree.IElementType
import com.intellij.psi.tree.TokenSet

class QuillTokenType(debugName: String) : IElementType(debugName, QuillLanguage)

object QuillTokens {
    @JvmField val COMMENT = QuillTokenType("COMMENT")
    @JvmField val STRING = QuillTokenType("STRING")
    @JvmField val NUMBER = QuillTokenType("NUMBER")
    @JvmField val KEYWORD = QuillTokenType("KEYWORD")
    @JvmField val CONSTANT = QuillTokenType("CONSTANT")          // true false null
    @JvmField val SELF = QuillTokenType("SELF")                  // self super
    @JvmField val PRIMITIVE = QuillTokenType("PRIMITIVE")        // int float bool str void
    @JvmField val CLASS_NAME = QuillTokenType("CLASS_NAME")      // Capitalised names
    @JvmField val DECLARATION = QuillTokenType("DECLARATION")    // the name after def or class
    @JvmField val BUILTIN = QuillTokenType("BUILTIN")            // print, len, range, ...
    @JvmField val IDENTIFIER = QuillTokenType("IDENTIFIER")
    @JvmField val OPERATOR = QuillTokenType("OPERATOR")
    @JvmField val LPAREN = QuillTokenType("(")
    @JvmField val RPAREN = QuillTokenType(")")
    @JvmField val LBRACKET = QuillTokenType("[")
    @JvmField val RBRACKET = QuillTokenType("]")
    @JvmField val LBRACE = QuillTokenType("{")
    @JvmField val RBRACE = QuillTokenType("}")
    @JvmField val COMMA = QuillTokenType(",")
    @JvmField val DOT = QuillTokenType(".")
    @JvmField val COLON = QuillTokenType(":")

    val COMMENTS = TokenSet.create(COMMENT)
    val STRINGS = TokenSet.create(STRING)
    val WHITESPACE = TokenSet.create(TokenType.WHITE_SPACE)

    // the same keyword set as quill.py's KEYWORDS, plus the contextual `native` and `namespace`
    val KEYWORDS = setOf(
        "class", "def", "static", "return", "if", "elif", "else", "while", "for", "in", "new",
        "and", "or", "xor", "not", "break", "continue", "pass", "weak", "public", "private",
        "protected", "abstract", "interface", "instanceof", "as", "try", "catch", "finally",
        "throw", "bring", "native", "namespace",
    )
    val CONSTANTS = setOf("true", "false", "null")
    val SELVES = setOf("self", "super")
    val PRIMITIVES = setOf("int", "float", "bool", "str", "void")
    val BUILTINS = setOf("print", "len", "range", "input", "heap_live", "abs", "min", "max")
}

/**
 * Tokens as quill.py's TOKEN_RE reads them. The state remembers that the last keyword was
 * `def` (1) or `class` (2), so the name that follows is highlighted as a declaration; the
 * editor restarts the lexer at any token with that state.
 */
class QuillLexer : LexerBase() {
    private var buffer: CharSequence = ""
    private var end = 0
    private var tokenStart = 0
    private var tokenEnd = 0
    private var tokenType: IElementType? = null
    private var state = 0
    private var stateAtToken = 0

    override fun start(buffer: CharSequence, startOffset: Int, endOffset: Int, initialState: Int) {
        this.buffer = buffer
        this.end = endOffset
        this.tokenEnd = startOffset
        this.state = initialState
        advance()
    }

    override fun getState() = stateAtToken
    override fun getTokenType() = tokenType
    override fun getTokenStart() = tokenStart
    override fun getTokenEnd() = tokenEnd
    override fun getBufferSequence() = buffer
    override fun getBufferEnd() = end

    override fun advance() {
        tokenStart = tokenEnd
        stateAtToken = state
        if (tokenStart >= end) { tokenType = null; return }
        var i = tokenStart
        val c = buffer[i]
        tokenType = when {
            c == ' ' || c == '\t' || c == '\n' || c == '\r' -> {
                while (i < end && buffer[i].let { it == ' ' || it == '\t' || it == '\n' || it == '\r' }) i++
                TokenType.WHITE_SPACE
            }
            c == '#' -> {
                while (i < end && buffer[i] != '\n') i++
                QuillTokens.COMMENT
            }
            c == '"' -> {
                i++
                while (i < end && buffer[i] != '"' && buffer[i] != '\n') i += if (buffer[i] == '\\' && i + 1 < end && buffer[i + 1] != '\n') 2 else 1
                if (i < end && buffer[i] == '"') i++
                state = 0
                QuillTokens.STRING
            }
            c.isDigit() -> {
                if (c == '0' && i + 1 < end && buffer[i + 1] in "xXbB") {
                    i += 2
                    while (i < end && (buffer[i].isLetterOrDigit() || buffer[i] == '_')) i++
                } else {
                    while (i < end && buffer[i].isDigit()) i++
                    if (i + 1 < end && buffer[i] == '.' && buffer[i + 1].isDigit()) {
                        i++
                        while (i < end && buffer[i].isDigit()) i++
                    }
                }
                state = 0
                QuillTokens.NUMBER
            }
            c.isLetter() || c == '_' -> {
                while (i < end && (buffer[i].isLetterOrDigit() || buffer[i] == '_')) i++
                val word = buffer.subSequence(tokenStart, i).toString()
                val declaring = state != 0
                state = when (word) { "def" -> 1; "class", "interface" -> 2; else -> if (word == "static" || word == "abstract" || word in setOf("public", "private", "protected", "native")) state else 0 }
                when {
                    word in QuillTokens.KEYWORDS -> QuillTokens.KEYWORD
                    word in QuillTokens.CONSTANTS -> QuillTokens.CONSTANT
                    word in QuillTokens.SELVES -> QuillTokens.SELF
                    word in QuillTokens.PRIMITIVES -> QuillTokens.PRIMITIVE
                    declaring -> QuillTokens.DECLARATION
                    word[0].isUpperCase() -> QuillTokens.CLASS_NAME
                    word in QuillTokens.BUILTINS -> QuillTokens.BUILTIN
                    else -> QuillTokens.IDENTIFIER
                }
            }
            else -> {
                state = 0
                i++
                when (c) {
                    '(' -> QuillTokens.LPAREN
                    ')' -> QuillTokens.RPAREN
                    '[' -> QuillTokens.LBRACKET
                    ']' -> QuillTokens.RBRACKET
                    '{' -> QuillTokens.LBRACE
                    '}' -> QuillTokens.RBRACE
                    ',' -> QuillTokens.COMMA
                    '.' -> QuillTokens.DOT
                    ':' -> QuillTokens.COLON
                    in "-+*/%<>=!&|^~" -> {
                        while (i < end && buffer[i] in "-+*/%<>=!&|^~" && i - tokenStart < 4) i++
                        QuillTokens.OPERATOR
                    }
                    else -> TokenType.BAD_CHARACTER
                }
            }
        }
        tokenEnd = i
    }
}
