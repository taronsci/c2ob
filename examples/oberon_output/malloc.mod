MODULE malloc;
CONST
    intSize = SIZE(LONGINT);
TYPE
    intArr = ARRAY OF LONGINT;

    Person = RECORD
        age: LONGINT;
    END;
VAR
    n: LONGINT;
    arr: POINTER TO intArr;
    i : LONGINT;
    sum: LONGINT;
    tmp: LONGINT;
BEGIN
    n := 5;
    NEW(arr, 5 DIV SIZE(LONGINT));
    (* check if new worked? *)

    FOR i := 0 TO n DO
        arr[i] := i + 1;
    END;

    sum := 0;

    FOR i := 0 TO n DO
        SYSTEM.GET(arr + i * intSize, tmp); (* expects ADR in arg. *)
        sum := sum + tmp;
    END;

    (* free arr *)

END malloc.
