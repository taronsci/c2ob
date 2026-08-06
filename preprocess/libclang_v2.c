#include <clang-c/Index.h>
#include <stdio.h>
#include <stdlib.h>

void printEvalValue(CXCursor cursor) {
    CXEvalResult eval = clang_Cursor_Evaluate(cursor);

    if (!eval)
        return;

    switch (clang_EvalResult_getKind(eval)) {
        case CXEval_Int:
            printf(", %lld", clang_EvalResult_getAsLongLong(eval));
            break;
        case CXEval_Float:
            printf(", %f", clang_EvalResult_getAsDouble(eval));
            break;
        case CXEval_StrLiteral:
            printf(", \"%s\"", clang_EvalResult_getAsStr(eval));
            break;
        default:
            break;
    }

    clang_EvalResult_dispose(eval);
}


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


enum CXChildVisitResult visitor(CXCursor cursor,
                                CXCursor parent,
                                CXClientData client_data)
{
    int depth = *(int *)client_data;

    // indent(depth);

    CXString kind = clang_getCursorKindSpelling(
        clang_getCursorKind(cursor));

    CXString spelling = clang_getCursorSpelling(cursor);

    printf("%s", clang_getCString(kind));

    const char *name = clang_getCString(spelling);
    if (name && name[0])
        printf(" (%s)", name);


    CXType type = clang_getCursorType(cursor);
    CXString typeName = clang_getTypeSpelling(type);

    const char *typeStr = clang_getCString(typeName);

    if (typeStr && typeStr[0])
        printf(" : %s", typeStr);


    if (clang_getCursorKind(cursor) == CXCursor_VarDecl)
        printEvalValue(cursor);


    unsigned childCount = countChildren(cursor);

    printf(" %u\n", childCount);


    int childDepth = depth + 1;

    clang_visitChildren(cursor, visitor, &childDepth);


    clang_disposeString(typeName);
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

    int depth = 0;
    clang_visitChildren(root, visitor, &depth);


    clang_disposeTranslationUnit(tu);
    clang_disposeIndex(index);

    return 0;
}
