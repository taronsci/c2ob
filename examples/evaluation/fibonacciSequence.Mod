MODULE fibonacciSequence;
PROCEDURE fibb(n : LONGINT): HUGEINT;
VAR
    fnow: LONGINT;
    fnext: LONGINT;
    tempf: LONGINT;
BEGIN
	fnow := 0;
	fnext := 1;
	DEC(n);
	WHILE n > 0 DO
	    tempf := fnow + fnext;
		fnow := fnext;
		fnext := tempf;
	DEC(n);
END;

	RETURN fnext;
END fibb;

END fibonacciSequence.
