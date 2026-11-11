MODULE controlflowcorrect;
CONST
    RED = 0;
    GREEN = 1;
    BLUE = 2;
TYPE
    Color* = LONGINT;
VAR
    total, j : INTEGER;
    i : INTEGER;
    color : Color;
    b: INTEGER;
    a: INTEGER;
    y, bLoop: INTEGER;
    f: CHAR;
    h: LONGINT;
    fCase: LONGINT;
BEGIN
    j := 0;

    FOR i := 0 TO 4 BY 1 DO
        INC(total);
    END;

    FOR i := 0 TO 4 DO
        total := total + i;
    END;

    IF total > 3 THEN
        INC(total);
    END;

    color := 2;

    CASE color OF
        RED:
            total := total + 1;
            DEC(i);
    |   -1 + 2:
            INC(total, 2);
    |   BLUE:
            total := total + 3;
    ELSE
        DEC(total, 1);
    END;

    f := 'f';
    fCase := ORD('f');
    CASE fCase OF
        0:
            INC(i, 2);
            INC(j, 1);
            h := 8;
            INC(i, 1);
            j := j * 2;
    |   ORD('f'):
            h := 8;
            INC(i, 1);
            j := j * 2;
    |   -2:
            INC(fCase, 2);
            total := j;
            INC(j);
            INC(i, 3);
    ELSE
        DEC(i, 1);
    END;
    f := CHR(fCase);

    b := 0;
    WHILE b < 5 DO
        INC(i, 1);
        INC(b, 1);
    END;

    REPEAT
        INC(i, 1);
        INC(b, 1);
        i := 6;
        a := i;
    UNTIL ~(b < 10);

    y := 5;
    bLoop := 0;
    LOOP
        IF ~(i < 10) THEN EXIT END;

        IF i MOD 5 = 0 THEN
            (* nothing here *)
        ELSIF (i = 9) OR ~ODD(i) THEN
            EXIT
        ELSE
            INC(bLoop, 2);
            INC(bLoop)
        END;

        INC(i, 2);
        INC(j)
    END;

END controlflowcorrect.
