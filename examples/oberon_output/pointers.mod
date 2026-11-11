MODULE pointers;
    IMPORT SYSTEM, Out;
CONST
    answer = 42; (* static? *)
VAR
    counter : LONGINT; (* volatile? *)
    global : LONGINT;

PROCEDURE basicPointers();
TYPE
    IntType = ARRAY 1 OF LONGINT;
    P = POINTER TO IntType; (* need NEW for this to work *)
    C = POINTER TO IntType;
    M = POINTER TO IntType;
VAR
    x : IntType;
    p : P; (* SYSTEM.ADDRESS; (* integer sized address value *) *)
    c : C; (* SYSTEM.PTR; (* pointer type used to point to memory *) *)
    m : M; (* SYSTEM.PTR; *)
    a : LONGINT;
    tmp : LONGINT;
BEGIN
    NEW(p);
    NEW(c);
    NEW(m);

    x[0] := 42;
    Out.String("assigning to p"); Out.Ln;
    p^ := x; (* SYSTEM.ADR(x);*)
    Out.String("finished assigning to p"); Out.Ln;

    (* c := SYSTEM.VAL(C, x[0] + 1); *)
    a := SHORT(x[0] + 1);
    SYSTEM.GET(SYSTEM.ADR(a), c);

    a := SHORT(-x[0]); (* m^ := -x[0]; *)
    SYSTEM.GET(SYSTEM.ADR(a), m);

    (* printf("%d\n", *p); *)
    Out.Int(p[0], 0); Out.Ln;
    (*
        SYSTEM.GET(p, tmp); (* tmp = *(int *\)p; *)
        Out.Int(tmp, 0); Out.Ln;
    *)

    (*
        How to get address of p? SYSTEM.ADR?
        (* printf("%p\n", p); *)
        Out.String("0x"); Out.Hex(p, 0); Out.Ln;
    *)

    (*
        (* printf("%d\n", p); *)
        Out.Int(p, 0); Out.Ln; (* undefined in C *)
    *)

    (* printf("%p\n", c); *)
    Out.String("0x");
    Out.Hex(SYSTEM.VAL(LONGINT, c), 0);
    Out.Ln;

    Out.String("here1");     Out.Ln;
    (* printf("%d\n", *c); *)
    (* SYSTEM.GET(c, tmp); *)
    Out.String("here0");     Out.Ln;
    Out.Int(p[0], 0); Out.Ln;
    Out.String("here2");     Out.Ln;

    (*SYSTEM.PUT(p, 100); *)
    p[0] := 100;
END basicPointers;

PROCEDURE pointerArithmetic();
CONST
    intSize = SIZE(INTEGER);
VAR
    arr : ARRAY 5 OF INTEGER;
    p : SYSTEM.ADDRESS;
    tmp : INTEGER;
    g: INTEGER;
BEGIN
    arr[0] := 1;
    arr[1] := 2;
    arr[2] := 3;
    arr[3] := 4;
    arr[4] := 5;
    p := SYSTEM.ADR(arr[0]);

    p := p + 2; (* p++ *)

    SYSTEM.PUT(p + 2 * intSize, 99);
    SYSTEM.PUT(p, 98);

    SYSTEM.GET(p + 4 * intSize, tmp);
    g := tmp;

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
CONST
    intSize = SIZE(LONGINT);
VAR
    tmp: LONGINT;
BEGIN
    (* *a = *b *)
    SYSTEM.GET(b, tmp);
    SYSTEM.PUT(a, tmp);

    (* *a = *(b + 5) *)
    SYSTEM.GET(b + 5 * intSize, tmp);
    SYSTEM.PUT(a, tmp);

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
    counter := 0;
    global := 10;

    pointerAliasingNice(counter, global);
    basicPointers();
END pointers.
