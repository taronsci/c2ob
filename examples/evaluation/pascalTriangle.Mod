MODULE pascalTriangle;
IMPORT Out;
PROCEDURE pascaltriangle(n : LONGINT);
VAR
    c: LONGINT;
    i: LONGINT;
    j: LONGINT;
    k: LONGINT;
BEGIN
	FOR i := 0 TO n - 1 DO
	    c := 1;

		FOR j := 1 TO 2 * (n - 1 - i) DO
	        (*printf(SYSTEM.ADR(" ")); *)
			Out.String(" ");
		END;

		FOR k := 0 TO i DO
		    (*printf(SYSTEM.ADR("%3d "), c);*)
            Out.Int(c, 3); Out.String(" ");
		    c := c * (i - k) DIV (k + 1);
		END;
		(*printf(SYSTEM.ADR("\n"));*)
        Out.Ln;
	END;
END pascaltriangle;

BEGIN
	pascaltriangle(8);

END pascalTriangle.
