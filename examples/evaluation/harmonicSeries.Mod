MODULE harmonicSeries;
VAR
    i: LONGINT;
    n: LONGINT;
    n1: LONGINT;

PROCEDURE harmonic(n : LONGINT) : LONGREAL;
VAR
    h: LONGREAL;
    i: LONGREAL;
BEGIN
	h := 0;
	i := 1;
	LOOP
	    IF ~(i <= n) THEN
	        EXIT
		END;
		h := h + 1 / i;
		i := i + 1.0;
    END;

	RETURN h;
END harmonic;

BEGIN
    (*printf(SYSTEM.ADR("First 20 harmonic numbers:\n"));*)
    Out.String("First 20 harmonic numbers:"); Out.Ln;
    FOR i := 1 TO 20 DO
	    (*printf(SYSTEM.ADR("%2d  %8.6lf\n"), i, harmonic(i));*)
        Out.Int(i, 2); Out.String("  "); Out.LongReal(harmonic(i), 0); Out.Ln;
	END;

	FOR i := 1 TO 5 DO
		n1 := 2;
		WHILE harmonic(n1) <= i DO
		    INC(n1);
		END;

		(*printf(SYSTEM.ADR("First term > %d is at position %d\n"), i, n1);*)
        Out.String("First term > "); Out.Int(i, 0); Out.String("is at position "); Out.Int(n1, 0); Out.Ln;
	END;

END harmonicSeries.
