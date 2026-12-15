MODULE twoSum;
IMPORT Out;
VAR
    arr: ARRAY 5 OF LONGINT;
    sum: LONGINT;
    i: LONGINT;
    j: LONGINT;
    check: LONGINT;
BEGIN
	arr[0] := 0;
	arr[1] := 2;
	arr[2] := 11;
	arr[3] := 19;
	arr[4] := 90;
	sum := 21;
	check := 0;
	i := 0;

	LOOP
	    IF ~(i < 4) THEN
			EXIT
		END;
		j := i + 1;
		LOOP
		    IF ~(j < 5) THEN
				EXIT
			END;

			IF arr[i] + arr[j] = sum THEN
                (*printf(SYSTEM.ADR("[%d,%d]"), i, j); *)
	            Out.String("[");Out.Int(i, 0);Out.String(",");Out.Int(j, 0);Out.String("]");Out.Ln;
		        check := 1;
		        EXIT (* break *)
			END;
			INC(j);
        END;
        INC(i);
    END;

	IF check = 0 THEN
		(*printf(SYSTEM.ADR("[]")); *)
        Out.String("[]"); Out.Ln;
	END;
END twoSum.
