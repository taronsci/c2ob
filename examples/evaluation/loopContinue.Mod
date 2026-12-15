MODULE loopContinue;
IMPORT Out;
VAR
    i: LONGINT;

BEGIN
	FOR i := 1 TO 10 DO
	    LOOP
	        (*printf(SYSTEM.ADR("%d"), i);*)
			Out.Int(i, 0);
		    IF i MOD 5 = 0 THEN
		        (*printf(SYSTEM.ADR("\n"));*)
				Out.Ln;
		        EXIT (* contniue *)
		    END;
		    (*printf(SYSTEM.ADR(", "));*)
			Out.String(", ");

		    EXIT
	    END;
    END;
END loopContinue.
