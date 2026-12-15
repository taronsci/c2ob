MODULE ackermann;
VAR
m: LONGINT;
n: LONGINT;

PROCEDURE ackermann(m : LONGINT; n : LONGINT) : LONGINT;
BEGIN
	IF m = 0 THEN
	RETURN n + 1;
END;
	IF n = 0 THEN
	RETURN ackermann(m - 1, 1);
END;
	RETURN ackermann(m - 1, ackermann(m, n - 1));
END ackermann;

BEGIN
	FOR m := 0 TO 4 DO
	FOR n := 0 TO 6 - m DO
	(* printf(SYSTEM.ADR("A(%d, %d) = %d\n"), m, n, ackermann(m, n)); *)
END;
END;

END ackermann.
