MODULE rungeKutta;
IMPORT Out, MathL;
TYPE
    doubleArr = ARRAY OF LONGREAL;
    Func = PROCEDURE(var0: LONGREAL; var1: LONGREAL): LONGREAL;
VAR
    x: LONGREAL;
    y2: LONGREAL;
    x0: LONGREAL;
    x1: LONGREAL;
    dx: LONGREAL;
    i: LONGINT;
    n: LONGINT;
    y: POINTER TO doubleArr;

PROCEDURE rk4(f : Func; dx : LONGREAL; x : LONGREAL; y : LONGREAL) : LONGREAL;
VAR
    k1: LONGREAL;
    k2: LONGREAL;
    k3: LONGREAL;
    k4: LONGREAL;
BEGIN
	k1 := dx * f(x, y);
	k2 := dx * f(x + dx / 2, y + k1 / 2);
	k3 := dx * f(x + dx / 2, y + k2 / 2);
	k4 := dx * f(x + dx, y + k3);

	RETURN y + (k1 + 2 * k2 + 2 * k3 + k4) / 6;
END rk4;

PROCEDURE rate(x : LONGREAL; y : LONGREAL) : LONGREAL;
BEGIN
	RETURN x * MathL.sqrt(y);
END rate;

BEGIN
	x0 := 0;
	x1 := 10;
	dx := 0.1;
	n := ENTIER(1 + (x1 - x0) / dx) + 1; (* added +1 here *)

	NEW(y, n);
	y[0] := 1;
	FOR i := 1 TO n -1 DO
	    y[0 + i] := rk4(rate, dx, x0 + dx * (i - 1), y[0 + i - 1]);
	END;

	(*printf(SYSTEM.ADR("x\ty\trel. err.\n------------\n"));*)
	Out.Char("x"); Out.Char(CHR(9));
	Out.Char("y"); Out.Char(CHR(9));
	Out.String("rel. err. "); Out.Ln; Out.String("------------"); Out.Ln;

	FOR i := 0 TO n  BY 10 DO
	    x := x0 + dx * i;
		y2 := MathL.power(x * x / 4 + 1, 2);

		(*printf(SYSTEM.ADR("%g\t%g\t%g\n"), x, y[0 + i], y[0 + i] / y2 - 1);*)
		Out.LongReal(x, 0); Out.Char(CHR(9));
		Out.LongReal(y[0 + i], 0); Out.Char(CHR(9));
		Out.LongReal(y[0 + i] / y2 - 1, 0); Out.Ln;
	END;
END rungeKutta.
