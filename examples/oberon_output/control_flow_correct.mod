MODULE controlflow;
CONST (* should enum be done like this? *)
    RED = 0;
    GREEN = 1;
    BLUE = 2;
VAR
    total, j : INTEGER;
    i : INTEGER;
    color : INTEGER;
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
    END;

END controlflow.
