MODULE results;
IMPORT Out;
VAR
    i: LONGINT;
BEGIN
	FOR i := 1 TO 100 DO
	    IF (i MOD 15) = 0 THEN
			Out.String("FizzBuzz");
	        (*printf(SYSTEM.ADR("FizzBuzz"));*)
	    ELSIF (i MOD 3) = 0 THEN
	        Out.String("Fizz");
	        (*printf(SYSTEM.ADR("Fizz")); *)
	    ELSIF (i MOD 5) = 0 THEN
	        Out.String("Buzz");
	        (*printf(SYSTEM.ADR("Buzz")); *)
	    ELSE
	        Out.Int(i, 0);
	        (*printf(SYSTEM.ADR("%d"), i); *)
	    END;

	    Out.Ln;
	    (*printf(SYSTEM.ADR("\n")); *)
	END;
END results.
