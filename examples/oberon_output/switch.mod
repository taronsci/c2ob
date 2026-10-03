MODULE switch;
CONST
    RED = 0;
    GREEN = 1;
    BLUE = 2;
TYPE
    Color* = LONGINT;
VAR
    total, j, i: LONGINT;
    color: Color;

    tempSwitchVar: LONGINT;

    f: SHORTINT;
    h: LONGINT;
BEGIN
    j := 0;
    i := 0;

    color := GREEN;

    IF j = 5 THEN
        INC(j);
        tempSwitchVar := j;
    ELSE
        tempSwitchVar := total;
    END;

    CASE tempSwitchVar OF
        0:
            total := total - (total - 6);
            INC(total);
            DEC(i);
    |   -1:
      		total := total + 6; (* not translated *)
    |	5:
		total := total * j;
		INC(j);
    |	6:
		total := total + 3;
		DEC(total);
    ELSE
        DEC(total);
    END;

    CASE i OF
	1:
		INC(i);
		DEC(i);
		i := i + 2;
    |	2:
		INC(i);
		i := i + 2;
    |	0:
		INC(i);
		INC(i);
    ELSE
    END;

    CASE color OF
        RED:
            total := total + 1;
            DEC(i);
    |	-1 + 2:
            total := total + 2;
    |	BLUE:
            total := total + 3;
    ELSE
        DEC(total);
        total := total + 2;
    END;

    f := -2;

    CASE f OF
        0:
            i := i + 2;
            INC(j);
            h := 8;
            i := i + 1;
            j := j * 2;
    |	102: (*'f'*)
            h := 8;
            i := i + 1;
            j := j * 2;
    |	-2:
		f := f + 1;
		total := j;
		INC(j);
		i := i + 3;
    ELSE
        DEC(i);
    END;

END switch.
