MODULE pointersSystem;
IMPORT SYSTEM, Out;
CONST
    intSize = SIZE(LONGINT);
VAR
    a : LONGINT;

PROCEDURE basicPointers();
VAR
    x : LONGINT;
    p : SYSTEM.ADDRESS;

    tmp : LONGINT;
BEGIN
    x := 42;
    p := SYSTEM.ADR(x);

    (* REJECT: int *c = x+1; *)
    (* REJECT: *m = -x; *)

    (* printf("%d\n", *p); *)
    SYSTEM.GET(p, tmp);
    Out.Int(tmp, 0); Out.Ln;

    (* printf("%p\n", p); *)
    Out.String("0x"); Out.Hex(p, 0); Out.Ln;

    SYSTEM.PUT(p, -100);
END basicPointers;

PROCEDURE pointerArithmetic();
VAR
    arr : ARRAY 5 OF LONGINT;
    p : SYSTEM.ADDRESS;
    tmp : LONGINT;
BEGIN
    arr[0] := 1;
    arr[1] := 2;
    arr[2] := 3;
    arr[3] := 4;
    arr[4] := 5;
    p := SYSTEM.ADR(arr);

    INC(p, intSize); (* p++ *)

    SYSTEM.PUT(p + 2 * intSize, 99);
    SYSTEM.PUT(p, 98);

    SYSTEM.GET(p + 2 * intSize, tmp);
    Out.Int(tmp, 0); Out.Ln;

    SYSTEM.GET(p, tmp);
    Out.Int(tmp, 0); Out.Ln;
END pointerArithmetic;


PROCEDURE pointerToPointer();
VAR
    x : INTEGER;
    p : SYSTEM.ADDRESS;
    pp : SYSTEM.ADDRESS;
    tmpAdr : SYSTEM.ADDRESS;
    tmp : INTEGER;
BEGIN
    x := -5;
    p := SYSTEM.ADR(x);
    pp := SYSTEM.ADR(p);

    SYSTEM.GET(pp, tmpAdr);
    SYSTEM.PUT(tmpAdr, 20);

    (* REJECT: *pp = 10; *)

    SYSTEM.PUT(pp, 10);  (* print works after this here :) *)

    SYSTEM.GET(pp, tmpAdr);
    SYSTEM.GET(tmpAdr, tmp);
    Out.Int(tmp, 0); Out.Ln;
END pointerToPointer;

PROCEDURE voidPointer();
VAR
    x : LONGINT;
    p : SYSTEM.PTR; (* void pointer *)
    q : SYSTEM.ADDRESS;
    tmp : LONGINT;
BEGIN
    x := 123;
    p := SYSTEM.VAL(SYSTEM.PTR, SYSTEM.ADR(x));

    q := SYSTEM.VAL(SYSTEM.ADDRESS, p);
    SYSTEM.PUT(q, 456);

    Out.Int(x, 0); Out.Ln;
END voidPointer;

PROCEDURE constPointers();
VAR
    x : LONGINT;
    p : SYSTEM.ADDRESS; (* const int *p *)
    q : SYSTEM.ADDRESS; (* int *const q *)
    g : LONGINT;
    tmp : LONGINT;
BEGIN
    x := 1;
    p := SYSTEM.ADR(x);
    q := SYSTEM.ADR(x);

    g := 2;
    p := SYSTEM.ADR(g);

    SYSTEM.PUT(q, 3);

    SYSTEM.GET(p, tmp);
    Out.Int(tmp, 0); Out.Ln;

    SYSTEM.GET(q, tmp);
    Out.Int(tmp, 0); Out.Ln;
END constPointers;

PROCEDURE abs(num : LONGINT) : LONGINT;
BEGIN
    IF num < 0 THEN
        RETURN -num;
    ELSE
        RETURN num;
    END;
END abs;

PROCEDURE functionPointer();
(*TYPE
     FP = PROCEDURE(v : LONGINT): LONGINT; *)
VAR
    fp : PROCEDURE(v : LONGINT): LONGINT;
    r : LONGINT;
BEGIN
    fp := abs;
    r := fp(-5);

    Out.Int(r, 0); Out.Ln;
    (* (void) r *)
END functionPointer;

PROCEDURE pointerComparison();
VAR
    arr : ARRAY 4 OF LONGINT;
    p : SYSTEM.ADDRESS;
    q : SYSTEM.ADDRESS;
BEGIN
    p := SYSTEM.ADR(arr[0]);
    q := SYSTEM.ADR(arr[3]);

    IF p < q THEN
        SYSTEM.PUT(p, 1);
    END;
END pointerComparison;


PROCEDURE pointerAliasing(a, b : SYSTEM.ADDRESS);
BEGIN
    SYSTEM.PUT(a, 10); (* what if a was a double *)
    SYSTEM.PUT(b, 20);
END pointerAliasing;

PROCEDURE pointerAliasingNice(VAR a, b : LONGINT);
BEGIN
    a := b;
    a := 10;
    b := 20;
END pointerAliasingNice;

BEGIN
    (*basicPointers();*)
    pointerArithmetic();
    (*pointerToPointer();
    voidPointer();
    constPointers();
    a := abs(5);
    functionPointer();
    pointerComparison();*)
END pointersSystem.
