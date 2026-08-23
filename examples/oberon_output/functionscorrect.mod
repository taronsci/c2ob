MODULE functionscorrect;
VAR
    a : INTEGER;
    b : INTEGER;
    c : INTEGER;
    d : INTEGER;
    e : CHAR;
    f : INTEGER;
    g : INTEGER;
    h : CHAR;
    i : INTEGER;
    j : ARRAY 3 OF INTEGER;

PROCEDURE add(a : INTEGER; b : INTEGER) : INTEGER;
VAR
    c : INTEGER;
BEGIN
    c := a + b;
    RETURN c
END add;

PROCEDURE square(x : INTEGER) : INTEGER;
BEGIN
    IF x = 0 THEN
        RETURN x;
    END;

    RETURN x * x;
END square;

PROCEDURE doSth(a : CHAR; b : INTEGER);
VAR
    g : INTEGER;
    l : INTEGER;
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
        CHAR -> INTEGER => ORD: ordinal number  of character
        INTEGER -> CHAR => CHR: character with ordinal number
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
