#include <clang-c/Index.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>

struct VisitorData {
    int depth;
    CXTranslationUnit tu;
};

void indent(int depth) {
    while (depth--)
        printf("  ");
}

/*
 * Count children of a cursor.
 */
struct CountData {
    unsigned count;
};


enum CXChildVisitResult countVisitor(CXCursor cursor,
                                     CXCursor parent,
                                     CXClientData client_data)
{
    struct CountData *data = client_data;
    data->count++;

    return CXChildVisit_Continue;
}


unsigned countChildren(CXCursor cursor)
{
    struct CountData data = {0};

    clang_visitChildren(cursor, countVisitor, &data);

    return data.count;
}


/*
 * Print source token for literals.
 */
void printLiteralValue(CXTranslationUnit tu, CXCursor cursor)
{
    CXSourceRange range = clang_getCursorExtent(cursor);

    CXToken *tokens = NULL;
    unsigned numTokens = 0;

    clang_tokenize(tu, range, &tokens, &numTokens);

    if (numTokens > 0) {
        CXString token = clang_getTokenSpelling(tu, tokens[0]);

        const char *value = clang_getCString(token);

        if (value && value[0])
            printf(" value=`%s`", value);

        clang_disposeString(token);
    }

    clang_disposeTokens(tu, tokens, numTokens);
}

static void printUnaryOperator(CXTranslationUnit tu, CXCursor cursor)
{
    CXSourceRange range = clang_getCursorExtent(cursor);

    CXToken *tokens = NULL;
    unsigned numTokens = 0;

    clang_tokenize(tu, range, &tokens, &numTokens);

    char operator[3] = "";   /* ++, --, or one-character operator */
    const char *position = NULL;

    for (unsigned i = 0; i < numTokens; i++) {
        CXString spelling =
            clang_getTokenSpelling(tu, tokens[i]);

        const char *text =
            clang_getCString(spelling);

        if (text &&
            (strcmp(text, "++") == 0 ||
             strcmp(text, "--") == 0 ||
             strcmp(text, "+") == 0 ||
             strcmp(text, "-") == 0 ||
             strcmp(text, "&") == 0 ||
             strcmp(text, "*") == 0 ||
             strcmp(text, "~") == 0 ||
             strcmp(text, "!") == 0)) {

            /* Take only the FIRST matching operator. */
            strncpy(operator, text, sizeof(operator) - 1);
            operator[sizeof(operator) - 1] = '\0';

            /*
             * For ++i / --i the operator is the first token.
             * For i++ / i-- the operator is the last token.
             */
            if (i == 0)
                position = "pre";
            else if (i == numTokens - 1)
                position = "post";

            clang_disposeString(spelling);
            break;
        }

        clang_disposeString(spelling);
    }

    if (operator[0] != '\0') {
        printf(" op=`%s` pos=`%s`",
               operator,
               position ? position : "");
    }

    clang_disposeTokens(tu, tokens, numTokens);
}

void printSourceRange(CXTranslationUnit tu, CXSourceRange range)
{
    CXSourceLocation start = clang_getRangeStart(range);
    CXSourceLocation end   = clang_getRangeEnd(range);

    CXFile startFile;
    CXFile endFile;

    unsigned startLine, startColumn, startOffset;
    unsigned endLine, endColumn, endOffset;

    clang_getExpansionLocation(
        start,
        &startFile,
        &startLine,
        &startColumn,
        &startOffset
    );

    clang_getExpansionLocation(
        end,
        &endFile,
        &endLine,
        &endColumn,
        &endOffset
    );

    CXString filename = clang_getFileName(startFile);
    // source=%u:%u-%u:%u
    printf(" line=`%u` column=`%u` offsets=`%u-%u`",
           // clang_getCString(filename),
           startLine,
           startColumn,
           // endLine,
           // endColumn,
           startOffset,
           endOffset);

    clang_disposeString(filename);
}

typedef struct {
    char *data;
    size_t len;
    size_t cap;
    int failed;
} Buffer;

static void appendf(Buffer *b, const char *fmt, ...) {
    if (b->failed)
        return;

    va_list ap;
    va_start(ap, fmt);
    va_list copy;
    va_copy(copy, ap);
    int needed = vsnprintf(NULL, 0, fmt, copy);
    va_end(copy);

    if (needed < 0) {
        b->failed = 1;
        va_end(ap);
        return;
    }

    size_t required = b->len + (size_t)needed + 1;
    if (required > b->cap) {
        size_t cap = b->cap ? b->cap : 128;
        while (cap < required)
            cap *= 2;

        char *p = realloc(b->data, cap);
        if (!p) {
            b->failed = 1;
            va_end(ap);
            return;
        }
        b->data = p;
        b->cap = cap;
    }

    vsnprintf(b->data + b->len, b->cap - b->len, fmt, ap);
    b->len += (size_t)needed;
    va_end(ap);
}

static void append_qualifiers(Buffer *b, CXType type) {
    if (clang_isConstQualifiedType(type)) {
        appendf(b, "C");
    }
    if (clang_isVolatileQualifiedType(type)) {
        appendf(b, "V");
    }
    if (clang_isRestrictQualifiedType(type)) {
        appendf(b, "R");
    }
}

static void append_layer_separator(Buffer *layers, int *has_layer) {
    if (*has_layer) {
        appendf(layers, ",");
    }
    *has_layer = 1;
}

/* Produces a newly allocated DSL string, or NULL on allocation failure. */
static char *format_type(CXType type, int depth) {
    if (depth > 128 || type.kind == CXType_Invalid)
        return NULL;

    Buffer layers = {0};
    int has_layer = 0;

    /* Follow wrappers from the outside inward; save them for output after
       the base type. Function arguments are formatted recursively. */
    for (int i = 0; i < 128; ++i) {
        switch (type.kind) {
        case CXType_Pointer:
            append_layer_separator(&layers, &has_layer);
            append_qualifiers(&layers, type);
            appendf(&layers, "P");
            type = clang_getPointeeType(type);
            continue;

        case CXType_ConstantArray:
        case CXType_IncompleteArray:
        case CXType_VariableArray:
        case CXType_DependentSizedArray: {
            append_layer_separator(&layers, &has_layer);
            append_qualifiers(&layers, type);

            if (type.kind == CXType_ConstantArray) {
                long long n = clang_getArraySize(type);
                if (n >= 0)
                    appendf(&layers, "A%lld", n);
                else
                    appendf(&layers, "A?");
            } else {
                appendf(&layers, "A?");
            }

            type = clang_getArrayElementType(type);
            continue;
        }

        case CXType_FunctionProto:
        case CXType_FunctionNoProto: {
            append_layer_separator(&layers, &has_layer);
            append_qualifiers(&layers, type);

            int n = clang_getNumArgTypes(type);
            if (n < 0) {
                appendf(&layers, "F?");
            } else {
                appendf(&layers, "F%d", n);

                CXType fn_type = clang_getCanonicalType(type);
                if (fn_type.kind == CXType_FunctionProto &&
                    clang_isFunctionTypeVariadic(fn_type)) {
                    appendf(&layers, "v", n);
                }

                /* F0 has no argument list; F<N> with N > 0 includes it. */
                if (n > 0) {
                    appendf(&layers, "(");
                    for (int argIndex = 0; argIndex < n; ++argIndex) {
                        if (argIndex)
                            appendf(&layers, ";"); // this was `,` changed it to not confuse with layer comma, might separate later

                        CXType arg = clang_getArgType(type, (unsigned)argIndex);
                        if (arg.kind == CXType_Invalid) {
                            layers.failed = 1;
                            break;
                        }

                        char *argType = format_type(arg, depth + 1);
                        if (!argType) {
                            layers.failed = 1;
                            break;
                        }
                        appendf(&layers, "%s", argType);
                        free(argType);
                    }
                    appendf(&layers, ")");
                }
            }

            type = clang_getResultType(type);
            continue;
        }

        default:
            goto found_base;
        }
    }

found_base:
    if (layers.failed) {
        free(layers.data);
        return NULL;
    }

    Buffer result = {0};

    append_qualifiers(&result, type);

    char category = 'p';
    char baseName[512] = "";

    /* Resolve elaborated types such as "struct Point" to their named type. */
    while (type.kind == CXType_Elaborated) {
        CXType named = clang_Type_getNamedType(type);
        if (named.kind == CXType_Invalid || clang_equalTypes(named, type))
            break;
        type = named;
    }

    if (type.kind == CXType_Record) {
        CXCursor decl = clang_getTypeDeclaration(type);
        enum CXCursorKind kind = clang_getCursorKind(decl);

        if (kind == CXCursor_StructDecl)
            category = 's';
        else if (kind == CXCursor_UnionDecl)
            category = 'u';

        CXString name = clang_getCursorSpelling(decl);
        const char *text = clang_getCString(name);
        if (text && text[0])
            snprintf(baseName, sizeof baseName, "%s", text);
        clang_disposeString(name);
    } else if (type.kind == CXType_Enum) {
        category = 'e';

        CXCursor decl = clang_getTypeDeclaration(type);
        CXString name = clang_getCursorSpelling(decl);
        const char *text = clang_getCString(name);
        if (text && text[0])
            snprintf(baseName, sizeof baseName, "%s", text);
        clang_disposeString(name);
    }

    if (!baseName[0]) {
        CXType unqualified = clang_getUnqualifiedType(type);
        CXString spelling = clang_getTypeSpelling(unqualified);
        const char *text = clang_getCString(spelling);
        if (text)
            snprintf(baseName, sizeof baseName, "%s", text);
        clang_disposeString(spelling);
    }

    appendf(&result, "%c:%s|", category, baseName);
    if (layers.data)
        appendf(&result, "%s", layers.data);

    free(layers.data);

    if (result.failed) {
        free(result.data);
        return NULL;
    }

    if (!result.data)
        return strdup("");

    return result.data;
}

static const char *storage_name(enum CX_StorageClass sc) {
    switch (sc) {
    case CX_SC_Extern:                return "extern";
    case CX_SC_Static:                return "static";
    case CX_SC_Auto:                  return "auto";
    case CX_SC_Register:              return "register";
    case CX_SC_PrivateExtern:         return "private_extern";
    case CX_SC_OpenCLWorkGroupLocal:  return "opencl_work_group_local";
    case CX_SC_None:
    case CX_SC_Invalid:
    default:                          return NULL;
    }
}

/*
 * Print one AST node.
 */
enum CXChildVisitResult visitor(CXCursor cursor,
                                CXCursor parent,
                                CXClientData client_data)
{
    struct VisitorData *data = client_data;

    int depth = data->depth;
    indent(depth); // remove later

    enum CXCursorKind cursorKind = clang_getCursorKind(cursor);

    CXString kind = clang_getCursorKindSpelling(cursorKind);
    CXString spelling = clang_getCursorSpelling(cursor);

    printf("%s", clang_getCString(kind));


    const char *name = clang_getCString(spelling);

    if (name && name[0])
        printf(" name=`%s`", name);

    CXType type = clang_getCursorType(cursor);

    if (cursorKind == CXCursor_FunctionDecl) {

        printf(" variadic=`");
        if (clang_Cursor_isVariadic(cursor)) {
            printf("true`");
        } else {
            printf("false`");
        }

        CXType resultType = clang_getResultType(type);
        // CXString resultTypeName = clang_getTypeSpelling(resultType);

        char *dsl = format_type(resultType, 0);
        if (dsl) {
            printf(" return=`%s`", dsl);
            free(dsl);
        }
        // printf(" return=`%s`",
               // clang_getCString(resultTypeName));

        unsigned numArgs = clang_Cursor_getNumArguments(cursor);

        printf(" args_count=`%u`", numArgs);
    /*
        if (numArgs > 0) {
            printf(" args=`");
        }

        for (unsigned i = 0; i < numArgs; i++) {
            CXCursor arg = clang_Cursor_getArgument(cursor, i);

            CXType argType = clang_getCursorType(arg);
            CXString argTypeName = clang_getTypeSpelling(argType);

            if (i) {
                printf(";");
            }

            char *dsl = format_type(argType, 0);
            if (dsl) {
                printf("%s", dsl);
                free(dsl);
            }
            // printf("%s",
                   // clang_getCString(argTypeName));

            clang_disposeString(argTypeName);
        }

        if (numArgs > 0){
            printf("`");
        }
    */
        // printf("`");

        // clang_disposeString(resultTypeName);

    } else if (cursorKind == CXCursor_UnaryOperator) {
        printUnaryOperator(data->tu, cursor);
    } else if (cursorKind == CXCursor_UnaryExpr) {
        // not exposed
    } else if (cursorKind == CXCursor_TypedefDecl) {
        CXType underlyingType = clang_getTypedefDeclUnderlyingType(cursor);
        // CXString underlyingTypeName =
            // clang_getTypeSpelling(underlyingType);
//
        // const char *underlyingTypeStr =
            // clang_getCString(underlyingTypeName);
//
        // if (underlyingTypeStr && underlyingTypeStr[0])
            // printf(" underlying=`%s`", underlyingTypeStr);

        char *dsl = format_type(underlyingType, 0);
        if (dsl) {
            printf(" underlying=`%s`", dsl);
            free(dsl);
        }

        // if (underlyingType.kind == CXType_Pointer) {
            // CXType pointee = clang_getPointeeType(underlyingType);
//
            // if (pointee.kind == CXType_FunctionProto) {
                // printf(" callback=\"true\"");
            // }
        // }

        // clang_disposeString(underlyingTypeName);
    }

    char *dsl = format_type(type, 0);
    if (dsl) {
        printf(" type=`%s`", dsl);
        free(dsl);
    }

    const char *storage = storage_name(clang_Cursor_getStorageClass(cursor));
    if (storage)
        printf(" storage=`%s`", storage);

    CXSourceRange range = clang_getCursorExtent(cursor);
    printSourceRange(data->tu, range);

//     CXString typeName = clang_getTypeSpelling(type);
//     const char *typeStr = clang_getCString(typeName);
//
//     if (typeStr && typeStr[0])
//         printf(" type=`%s`", typeStr);
//
//     clang_disposeString(typeName);

    /*
     * Print literal values.
     */
    switch (cursorKind) {
        case CXCursor_IntegerLiteral:
        case CXCursor_FloatingLiteral:
        case CXCursor_StringLiteral:
        case CXCursor_CharacterLiteral:
            printLiteralValue(data->tu, cursor);
            break;

        default:
            break;
    }


    /*
     * Print number of children.
     */
    unsigned childCount = countChildren(cursor);

    printf(" children=`%u`\n", childCount);


    /*
     * Visit children.
     */
    struct VisitorData childData = {
        .depth = depth + 1,
        .tu = data->tu
    };

    clang_visitChildren(cursor, visitor, &childData);

    clang_disposeString(kind);
    clang_disposeString(spelling);

    return CXChildVisit_Continue;
}


int main(int argc, char *argv[])
{
    if (argc < 2) {
        fprintf(stderr, "Usage: %s <source file>\n", argv[0]);
        return 1;
    }


    const char *path = argv[1];


    CXIndex index = clang_createIndex(0, 0);


    CXTranslationUnit tu =
        clang_parseTranslationUnit(
            index,
            path,
            NULL,
            0,
            NULL,
            0,
            CXTranslationUnit_None);


    if (!tu) {
        fprintf(stderr, "Failed to parse\n");
        return 1;
    }


    CXCursor root = clang_getTranslationUnitCursor(tu);


    struct VisitorData data = {
        .depth = 0,
        .tu = tu
    };


    clang_visitChildren(root, visitor, &data);


    clang_disposeTranslationUnit(tu);
    clang_disposeIndex(index);


    return 0;
}
