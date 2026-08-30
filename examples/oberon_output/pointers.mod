MODULE pointers;
    IMPORT SYSTEM, Out;
CONST
    answer = 42; (* static? *)
VAR
    counter : INTEGER; (* volatile? *)
    global : INTEGER;
    tmp : INTEGER;

PROCEDURE basicPointers();
VAR
    x : INTEGER;
    p : SYSTEM.ADDRESS; (* integer sized address value *)
    c : SYSTEM.PTR; (*  pointer type used to point to memory *)
    m : SYSTEM.PTR;
    tmp : INTEGER;
BEGIN
    x := 42;
    p := SYSTEM.ADR(x);
    c := SYSTEM.VAL(SYSTEM.PTR, x + 1); (* casting *)
    m := SYSTEM.VAL(SYSTEM.PTR, -x);

    (* printf("%d\n", *p); *)
    SYSTEM.GET(p, tmp); (* tmp = *(int *\)p; *)
    Out.Int(tmp, 0); Out.Ln;

    (* printf("%p\n", p); *)
    Out.String("0x"); Out.Hex(p, 0); Out.Ln;

    (* printf("%d\n", p); *)
    Out.Int(p, 0); Out.Ln; (* undefined in C *)

    (* printf("%p\n", c); *)
    Out.String("0x");
    Out.Hex(SYSTEM.VAL(LONGINT, c), 0);
    Out.Ln;

    (* printf("%d\n", *c); *)
    SYSTEM.GET(c, tmp);
    Out.Int(tmp, 0); Out.Ln;

    SYSTEM.PUT(p, 100);
END basicPointers;

PROCEDURE pointerArithmetic();
VAR
    arr : ARRAY 5 OF INTEGER;
    p : SYSTEM.ADDRESS;
    tmp : INTEGER;
BEGIN
    arr[0] := 1;
    arr[1] := 2;
    arr[2] := 3;
    arr[3] := 4;
    arr[4] := 5;
    p := SYSTEM.ADR(arr[0]);

    p := p + 2; (* p++ *)

    SYSTEM.PUT(p + 4, 99);
    SYSTEM.PUT(p, 98);

    SYSTEM.GET(p + 4, tmp);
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
    x := 5;
    p := SYSTEM.ADR(x);
    pp := SYSTEM.ADR(p);

    SYSTEM.GET(pp, tmpAdr);
    SYSTEM.PUT(tmpAdr, 20);

    SYSTEM.PUT(pp, 10);  (* print works after this here :) *)

    SYSTEM.GET(pp, tmpAdr);
    SYSTEM.GET(tmpAdr, tmp);
    Out.Int(tmp, 0); Out.Ln;
END pointerToPointer;

PROCEDURE voidPointer();
VAR
    x : INTEGER;
    p : SYSTEM.PTR; (* void pointer *)
    q : SYSTEM.ADDRESS;
    tmp : INTEGER;
BEGIN
    x := 123;
    p := SYSTEM.VAL(SYSTEM.PTR, SYSTEM.ADR(x));

    q := SYSTEM.VAL(SYSTEM.ADDRESS, p);
    SYSTEM.PUT(q, 456);

    Out.Int(x, 0); Out.Ln;
END voidPointer;

PROCEDURE constPointers();
VAR
    x : INTEGER;
    p : SYSTEM.ADDRESS; (* const int *p *)
    q : SYSTEM.ADDRESS; (* int *const q *)
    g : INTEGER;
    tmp : INTEGER;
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

PROCEDURE abs(num : INTEGER) : INTEGER;
BEGIN
    IF num < 0 THEN
        RETURN -num;
    ELSE
        RETURN num;
    END;
END abs;

PROCEDURE functionPointer();
TYPE
     FP = PROCEDURE(v : INTEGER): INTEGER;
VAR
    fp : FP;
    r : INTEGER;
BEGIN
    fp := abs;
    r := fp(-5);

    Out.Int(r, 0); Out.Ln;
    (* (void) r *)
END functionPointer;

PROCEDURE pointerComparison();
VAR
    arr : ARRAY 4 OF INTEGER;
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

BEGIN
    pointerAliasing();
END pointers.
