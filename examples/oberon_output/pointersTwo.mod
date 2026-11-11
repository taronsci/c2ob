MODULE pointersComparison;
IMPORT Out, SYSTEM;

PROCEDURE basicPointersWithNew();
TYPE
    IntType = ARRAY 1 OF LONGINT;
    P = POINTER TO IntType;
    C = POINTER TO IntType;
    M = POINTER TO IntType;
VAR
    x : IntType;
    p : P;
    c : C;
    m : M;
    tmp : LONGINT;
    tmpPtr : SYSTEM.ADDRESS;
BEGIN
    Out.String("Without SYSTEM"); Out.Ln;
    NEW(p);
    NEW(c);
    NEW(m);

    x[0] := 42;
    p^ := x;

    tmp := SHORT(x[0] + 1);
    SYSTEM.GET(SYSTEM.ADR(tmp), c);

    tmp := SHORT(-x[0]);
    SYSTEM.GET(SYSTEM.ADR(tmp), m); (* OR m := SYSTEM.VAL(M, -x[0]); *)

    (* printf("%d\n", *p); *)
    Out.Int(p[0], 0); Out.Ln;

    (* printf("%p\n", p); *)
    Out.String("0x"); Out.Hex(SYSTEM.ADR(p), 0); Out.Ln;

    (* printf("%d\n", p); *)
    Out.Int(SYSTEM.VAL(LONGINT, p), 0); Out.Ln; (* undefined in C *)

    (* printf("%p\n", c); *)
    Out.String("0x"); Out.Hex(SYSTEM.VAL(LONGINT, c), 0); Out.Ln;

    (*
        (* printf("%d\n", *c); *)
        Out.Int(c[0], 0); Out.Ln; (* should be seg fault *)
    *)

    p[0] := 100;
END basicPointersWithNew;


PROCEDURE basicPointersWithSystem();
VAR
    x : LONGINT;
    p : SYSTEM.ADDRESS;
    (*
        c : SYSTEM.PTR;
        m : SYSTEM.PTR;
    *)

    tmp : LONGINT;
    tmpPtr : SYSTEM.ADDRESS;
BEGIN
    Out.String("With SYSTEM"); Out.Ln;
    x := 42;
    p := SYSTEM.ADR(x);

    (*c := SYSTEM.VAL(SYSTEM.PTR, x + 1); *)
    (* OR
        tmp := SHORT(x + 1);
        SYSTEM.GET(SYSTEM.ADR(tmp), c);
    *)

    (* m := SYSTEM.VAL(SYSTEM.PTR, -x); *)
    (*
        tmp := SHORT(-x);
        SYSTEM.GET(SYSTEM.ADR(tmp), c);
    *)

    (* printf("%d\n", *p); *)
    SYSTEM.GET(p, tmp);
    Out.Int(tmp, 0); Out.Ln;

    (* printf("%p\n", p); *)
    Out.String("0x"); Out.Hex(p, 0); Out.Ln;

    (* printf("%d\n", p); *) (* mabe reject this also *)
    Out.Int(SYSTEM.VAL(LONGINT, p), 0); Out.Ln; (* undefined in C *)

    (* printf("%p\n", c); *)
    (* Out.String("0x"); Out.Hex(SYSTEM.VAL(LONGINT, c), 0); Out.Ln; *)

    (*
        (* printf("%d\n", *c); *)
        SYSTEM.GET(c, tmp);
        Out.Int(tmp, 0); Out.Ln; (* should be seg fault *)
    *)

    SYSTEM.PUT(p, 100);
END basicPointersWithSystem;

BEGIN
    basicPointersWithNew();
    basicPointersWithSystem();
END pointersComparison.
