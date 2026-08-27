MODULE controlflowcorrect;
CONST (* should enum be done like this? Set type with consts *)
    RED = 0;
    GREEN = 1;
    BLUE = 2;
VAR
    (*color : SET; *)
    total, j : INTEGER;
    i : INTEGER;
    color : INTEGER;
    b: INTEGER;
    a: INTEGER;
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

(* i break then LOOP) *)
    FOR i := 5 TO 9 DO
        IF i MOD 5 = 0 THEN
            (* CONTINUE; *)
        ELSIF (i = 9) OR ~ODD(i) THEN (* not compiling.. *)
            (* BREAK; *)
        ELSE
            INC(b, 2);
        END;

        INC(b, 1);
    END;
    LOOP
        IF i MOD 5 = 0 THEN
            IF
             INC(i, 2);
             INC(j);
        ELSE
        END;

        IF i < 10 THEN EXIT END;
        INC(i, 2);
        INC(j);
    END;
END controlflowcorrect.
