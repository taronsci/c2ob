MODULE functionscorrect;
TYPE
    array = POINTER TO ARRAY OF LONGINT;
VAR
    a : LONGINT;
    b : LONGINT;
    c : LONGINT;
    d : LONGINT;
    e : CHAR;
    f : LONGREAL;
    g : LONGREAL;
    h : CHAR;
    i : LONGINT;
    j : ARRAY 3 OF LONGINT;

PROCEDURE add(a : LONGINT; b : LONGINT) : LONGREAL;
VAR
    c : LONGINT;
BEGIN
    c := a + b;
    RETURN c
END add;

PROCEDURE square(x : LONGINT) : LONGINT;
BEGIN
    IF x = 0 THEN
        RETURN x;
    END;

    RETURN x * x;
END square;

PROCEDURE doSth(a : CHAR; b : LONGINT);
VAR
    g : LONGINT;
    l : LONGINT;
    v : CHAR;
BEGIN
    IF b = 5 THEN
        g := 7
    ELSE
        g := 6
    END;

    IF a # 0X THEN (* if a is not '\0' then this is always true *)
        l := 7
    ELSE
        l := 6
    END;

    IF 3 # 0 THEN (* if 3 is not 0 then this is always true *)
        l := 2
    ELSE
        l := 10
    END;

    (*
        CHAR -> LONGINT => ORD: ordinal number  of character
        LONGINT -> CHAR => CHR: character with ordinal number
    *)
    v := CHR(ORD(a) + 5);

END doSth;


BEGIN
    a := 5;
    b := add(a, 4);
    c := square(b);
    d := square(10);
    e := 'b';
    f := add(ORD(e), 4);
    g := add(ORD('b'), 4);

    h := CHR(square(9));
    i := ORD('t');

    doSth('a', 5);
    doSth(CHR(48), square(2));

    h := CHR(square(9));

    j[0] := 0;
    j[1] := ORD('p');
    j[2] := square(8);

END functionscorrect.
