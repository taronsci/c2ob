MODULE controlflowcorrect;
CONST
    RED = 0;
    GREEN = 1;
    BLUE = 2;
VAR
    colorenum : SET;
    total, j : INTEGER;
    i : INTEGER;
    color : INTEGER;
    b: INTEGER;
    a: INTEGER;
    y, bLoop: INTEGER;
BEGIN
    colorEnum := {RED, GREEN, BLUE};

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
            INC(i, -1);
    |   GREEN:
            INC(total, 2);
    |   BLUE:
            total := total + 3;
    ELSE
        DEC(total, 1);
    END;

    CASE i OF
        0:
            INC(i, 2);
            INC(j, 1);
            INC(i, 1);
            j := j * 2;
    |   1:
            INC(i, 1);
            j := j * 2;
    |   2:
            INC(i, 3);
    ELSE
        DEC(i, 1);
    END;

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
