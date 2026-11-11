MODULE other;
IMPORT SYSTEM;
TYPE
    Item1 = RECORD
        value: INTEGER;
    END;
    Item1Array = POINTER TO ARRAY OF Item1; (* pointer to entire array object? *)

    Item2 = RECORD
        value: SYSTEM.ADDRESS; (* supposed to point to int *)
    END;
    Item2Array = POINTER TO ARRAY OF Item2;

    Container1 = RECORD
        items: Item1Array;
    END;

    Container2 = RECORD
        items: Item2Array;
    END;

    (* Item1ArrayPtr = POINTER TO Item1Array; *)
    Container3 = RECORD
        items: SYSTEM.ADDRESS; (* Item1ArrayPtr; *)
    END;

    Container4 = RECORD
        items: SYSTEM.ADDRESS;
    END;

VAR
    items: Item1Array;
    container1: Container1;
    result: INTEGER;

PROCEDURE foo1(VAR container: Container1; index: INTEGER): INTEGER;
BEGIN
    RETURN container.items[index].value;
END foo1;

PROCEDURE foo2(VAR container: Container2; index: INTEGER): INTEGER;
VAR
    ret: INTEGER;
BEGIN
    SYSTEM.GET(container.items[index].value, ret);
    (* ret := SYSTEM.VAL(INTEGER, container.items[index].value); *)
    RETURN ret;
END foo2;

PROCEDURE foo3(VAR container: Container2; index: INTEGER): INTEGER;
VAR
    ret: INTEGER;
BEGIN
    SYSTEM.GET(container.items[index].value, ret);
    RETURN ret;
END foo3;

PROCEDURE foo4(VAR container: Container2; index: INTEGER): INTEGER;
VAR
    ret: INTEGER;
BEGIN
    SYSTEM.GET(container.items[index].value, ret);
    RETURN ret;
END foo4;

BEGIN
    NEW(items, 3);

    items[0].value := 10;
    items[1].value := 20;
    items[2].value := 30;

    container1.items := items;

    result := foo1(container1, 1);

END other.
