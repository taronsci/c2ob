MODULE arrays;
TYPE
    IntArr = ARRAY OF INTEGER;
    IntArrPtr = POINTER TO IntArr;
VAR
    a : ARRAY 5 OF INTEGER;
    matrix: ARRAY 3, 4 OF INTEGER;

     b: ARRAY 10 OF LONGINT;
     p: POINTER TO LONGINT; (* NEED to import system *)

    s1: ARRAY 6 OF CHAR;
    s2: ARRAY 6 OF CHAR;

PROCEDURE arrayParameter(VAR a : ARRAY OF INTEGER);
BEGIN (* should probably check if the length is enough *)
    a[0] := 42
END arrayParameter;

PROCEDURE staticArrayParameter(VAR a : ARRAY OF INTEGER);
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
    (* array basics *)
    a[0] := 1;
    a[1] := 2;
    a[2] := 3;
    a[3] := 4;
    a[4] := 5;

    a[2] := 10;

    (* multidimensional_arrays *)
    matrix[1][2] := 7;

    (* array decay *)
        (* not sure about this *)

    (* string array *)
    s1 := "hello";
    (* s2 *)
    s1[0] := 'H';

END arrays.
