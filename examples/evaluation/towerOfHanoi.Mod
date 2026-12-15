MODULE towerOfHanoi;
IMPORT Out;
PROCEDURE move(n : LONGINT; from : LONGINT; via : LONGINT; to : LONGINT);
BEGIN
	IF n > 1 THEN
	    move(n - 1, from, to, via);
	    (*printf(SYSTEM.ADR("Move disk from pole %d to pole %d\n"), from, to);*)
		Out.String("Move disk from pole ");Out.Int(from, 0);Out.String(" to pole "); Out.Int(to, 0); Out.Ln;
		move(n - 1, via, from, to);
	ELSE
	    (*printf(SYSTEM.ADR("Move disk from pole %d to pole %d\n"), from, to);*)
	    Out.String("Move disk from pole ");Out.Int(from, 0);Out.String(" to pole "); Out.Int(to, 0); Out.Ln;
	END;
END move;

BEGIN
	move(4, 1, 2, 3);
END towerOfHanoi.
