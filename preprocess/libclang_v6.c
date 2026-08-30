#include <clang-c/Index.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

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
    printf(" offsets=`%u-%u`",
           // clang_getCString(filename),
           // startLine,
           // startColumn,
           // endLine,
           // endColumn,
           startOffset,
           endOffset);

    clang_disposeString(filename);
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

        CXType resultType = clang_getResultType(type);
        CXString resultTypeName = clang_getTypeSpelling(resultType);

        printf(" return=`%s`",
               clang_getCString(resultTypeName));


        unsigned numArgs = clang_Cursor_getNumArguments(cursor);

        printf(" args=`[");

        for (unsigned i = 0; i < numArgs; i++) {
            CXCursor arg = clang_Cursor_getArgument(cursor, i);

            CXType argType = clang_getCursorType(arg);
            CXString argTypeName = clang_getTypeSpelling(argType);

            if (i)
                printf(",");

            printf("%s",
                   clang_getCString(argTypeName));

            clang_disposeString(argTypeName);
        }

        printf("]`");

        clang_disposeString(resultTypeName);

    } else if (cursorKind == CXCursor_UnaryOperator) {
        printUnaryOperator(data->tu, cursor);
    } else if (cursorKind == CXCursor_BinaryOperator || cursorKind == CXCursor_ArraySubscriptExpr || cursorKind == CXCursor_MemberRefExpr) {
        CXSourceRange range = clang_getCursorExtent(cursor);
        printSourceRange(data->tu, range);
    } else if (cursorKind == CXCursor_CStyleCastExpr) {
        CXString typeName = clang_getTypeSpelling(type);
        const char *typeStr = clang_getCString(typeName);

        if (typeStr && typeStr[0])
            printf(" type=`%s`", typeStr);

        clang_disposeString(typeName);

        CXSourceRange range = clang_getCursorExtent(cursor);
        printSourceRange(data->tu, range);
    } else if (cursorKind == CXCursor_TypedefDecl) {
        CXType underlyingType = clang_getTypedefDeclUnderlyingType(cursor);
        CXString underlyingTypeName =
            clang_getTypeSpelling(underlyingType);

        const char *underlyingTypeStr =
            clang_getCString(underlyingTypeName);

        if (underlyingTypeStr && underlyingTypeStr[0])
            printf(" underlying=`%s`", underlyingTypeStr);

        // if (underlyingType.kind == CXType_Pointer) {
            // CXType pointee = clang_getPointeeType(underlyingType);
//
            // if (pointee.kind == CXType_FunctionProto) {
                // printf(" callback=\"true\"");
            // }
        // }

        clang_disposeString(underlyingTypeName);
    } else {

        CXString typeName = clang_getTypeSpelling(type);

        const char *typeStr = clang_getCString(typeName);

        if (typeStr && typeStr[0])
            printf(" type=`%s`", typeStr);

        clang_disposeString(typeName);
    }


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
