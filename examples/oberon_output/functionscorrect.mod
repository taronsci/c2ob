MODULE functionscorrect;
VAR
    x : INTEGER;

PROCEDURE add(a : INTEGER; b : INTEGER) : INTEGER;
VAR
    c : INTEGER;
BEGIN
    c := a + b;
    RETURN c
END add;

PROCEDURE square(x : INTEGER) : INTEGER;
BEGIN
    RETURN x * x;
END square;

PROCEDURE doSth(a : CHAR; b : INTEGER);
BEGIN
END doSth;


BEGIN
    x := add(5, 4);
END functionscorrect.
