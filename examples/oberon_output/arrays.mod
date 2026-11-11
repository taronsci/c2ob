MODULE arrays;
IMPORT SYSTEM, Out;
CONST
    s2 = "world";
TYPE
    IntArr = ARRAY OF INTEGER;
    IntArrPtr = POINTER TO IntArr;

    Btype = ARRAY 10 OF LONGINT;
    P = POINTER TO Btype; (* doesn't work *)
VAR
    a : ARRAY 5 OF INTEGER;
    matrix: ARRAY 3, 4 OF INTEGER;

    b: Btype; (* ARRAY 10 OF LONGINT; *)
    p: P; (* POINTER TO ARRAY OF LONGINT; *) (*p: SYSTEM.ADDRESS; *)

    s1: ARRAY 6 OF CHAR;
    (*s2: ARRAY 6 OF CHAR; *)

PROCEDURE arrayParameter(VAR a : ARRAY 10 OF INTEGER);
BEGIN (* should probably check if the length is enough *)
    a[0] := 42
END arrayParameter;

PROCEDURE staticArrayParameter(VAR a : ARRAY 10 OF INTEGER);
BEGIN (* for static, maybe i can warn if length is less *)
    a[9] := 1
END staticArrayParameter;

PROCEDURE variableLengthArray(n : INTEGER) : IntArrPtr;
VAR
    a : IntArrPtr;
BEGIN
    NEW(a, n); (* dynamic allocation *)
    a[0] := 5;

    RETURN a;
END variableLengthArray;

BEGIN
    Out.String("array basics"); Out.Ln;
    (* array basics *)
    a[0] := 1;
    a[1] := 2;
    a[2] := 3;
    a[3] := 4;
    a[4] := 5;

    a[2] := 10;

    Out.String("multidimensional_arrays"); Out.Ln;
    (* multidimensional_arrays *)
    matrix[1][2] := 7;

    Out.String("array decay"); Out.Ln;
    (* array decay *)
    (*NEW(p); (* entire array is stored on heap *) *)
    p^ := b;
    p[5] := 1;

    Out.Int(p[5], 0); Out.Ln;
    Out.Int(b[5], 0); Out.Ln;

    (*
        p := SYSTEM.ADR(b[0]);
        SYSTEM.PUT(p + 4 * 5, 1);
        Out.Int(b[5], 0); Out.Ln;
    *)

    Out.String("string array"); Out.Ln;
    (* string array *)
    s1 := "hello";
    (* s2 *)
    s1[0] := 'H';

END arrays.
