MODULE numericalIntegration;
IMPORT Out;
TYPE
    Func = PROCEDURE(var0: LONGREAL): LONGREAL;

PROCEDURE intLeftrect(from : LONGREAL; to : LONGREAL; n : LONGREAL; func : Func) : LONGREAL;
VAR
h: LONGREAL;
sum: LONGREAL;
x: LONGREAL;
BEGIN
	h := (to - from) / n;
	sum := 0.0;
	x := from;
	LOOP
	IF ~(x (* with cast double_to_int *) <= to (* with cast double_to_int *) - h (* with cast double_to_int *)) THEN
	EXIT
END;
	sum := sum + func(x);
	x := x + h;
END;
	RETURN h * sum;
END intLeftrect;

PROCEDURE intRightrect(from : LONGREAL; to : LONGREAL; n : LONGREAL; func : Func) : LONGREAL;
VAR
h: LONGREAL;
sum: LONGREAL;
x: LONGREAL;
BEGIN
	h := (to - from) / n;
	sum := 0.0;
	x := from;
	LOOP
	IF ~(x (* with cast double_to_int *) <= to (* with cast double_to_int *) - h (* with cast double_to_int *)) THEN
	EXIT
END;
	sum := sum + func(x + h);
	x := x + h;
END;
	RETURN h * sum;
END intRightrect;

PROCEDURE intMidrect(from : LONGREAL; to : LONGREAL; n : LONGREAL; func : Func) : LONGREAL;
VAR
h: LONGREAL;
sum: LONGREAL;
x: LONGREAL;
BEGIN
	h := (to - from) / n;
	sum := 0.0;
	x := from;
	LOOP
	IF ~(x (* with cast double_to_int *) <= to (* with cast double_to_int *) - h (* with cast double_to_int *)) THEN
	EXIT
END;
	sum := sum + func(x + h / 2.0);
	x := x + h;
END;
	RETURN h * sum;
END intMidrect;

PROCEDURE intTrapezium(from : LONGREAL; to : LONGREAL; n : LONGREAL; func : Func) : LONGREAL;
VAR
h: LONGREAL;
sum: LONGREAL;
i: LONGINT;
BEGIN
	h := (to - from) / n;
	sum := func(from) + func(to);
	FOR i := 1 TO ENTIER(n - 1) (* with cast double_to_int *) DO
	sum := sum + 2.0 * func(from + i * h);
END;
	RETURN h * sum / 2.0;
END intTrapezium;

PROCEDURE intSimpson(from : LONGREAL; to : LONGREAL; n : LONGREAL; func : Func) : LONGREAL;
VAR
    h: LONGREAL;
    sum1: LONGREAL;
    sum2: LONGREAL;
    i: LONGINT;
    x: LONGREAL;
BEGIN
	h := (to - from) / n;
	sum1 := 0.0;
	sum2 := 0.0;
	FOR i := 0 TO ENTIER(n-1) (* with cast double_to_int *) DO
	    sum1 := sum1 + func(from + h * i + h / 2.0);
	END;

	FOR i := 1 TO ENTIER(n-1) (* with cast double_to_int *) DO
	    sum2 := sum2 + func(from + h * i);
	END;

	RETURN h / 6.0 * (func(from) + func(to) + 4.0 * sum1 + 2.0 * sum2);
END intSimpson;

PROCEDURE f3(x : LONGREAL) : LONGREAL;
BEGIN
	RETURN x;
END f3;

PROCEDURE f3a(x : LONGREAL) : LONGREAL;
BEGIN
	RETURN x * x / 2.0;
END f3a;

PROCEDURE f2(x : LONGREAL) : LONGREAL;
BEGIN
	RETURN 1.0 / x;
END f2;

PROCEDURE f1(x : LONGREAL) : LONGREAL;
BEGIN
	RETURN x * x * x;
END f1;

PROCEDURE f1a(x : LONGREAL) : LONGREAL;
BEGIN
	RETURN x * x * x * x / 4.0;
END f1a;

PROCEDURE testFunction(func : Func);
VAR
    from: LONGREAL;
    to: LONGREAL;
    n: LONGREAL;
    left: LONGREAL;
    right: LONGREAL;
    midpoint: LONGREAL;
    trapezium: LONGREAL;
    simpson: LONGREAL;
BEGIN
	from := 0.0;
	to := 1.0;
	n := 1000.0;
	left := intLeftrect(from, to, n, func);
	right := intRightrect(from, to, n, func);
	midpoint := intMidrect(from, to, n, func);
	trapezium := intTrapezium(from, to, n, func);
	simpson := intSimpson(from, to, n, func);

	Out.String("Left rectangles: "); Out.LongReal(left, 0); Out.Ln;
	Out.String("Right rectangles: "); Out.LongReal(right, 0); Out.Ln;
	Out.String("Midpoint: "); Out.LongReal(midpoint, 0); Out.Ln;
	Out.String("Trapezium:  "); Out.LongReal(trapezium, 0); Out.Ln;
	Out.String("Simpson: "); Out.LongReal(simpson, 0); Out.Ln; Out.Ln;
	(*printf(SYSTEM.ADR("  Left rectangles:  %.10f\n"), left);
	printf(SYSTEM.ADR("  Right rectangles: %.10f\n"), right);
	printf(SYSTEM.ADR("  Midpoint:         %.10f\n"), midpoint);
	printf(SYSTEM.ADR("  Trapezium:        %.10f\n"), trapezium);
	printf(SYSTEM.ADR("  Simpson:          %.10f\n\n"), simpson);*)
END testFunction;

BEGIN
	testFunction(f1);
    testFunction(f1a);

	testFunction(f2);

	testFunction(f3);
    testFunction(f3a);
END numericalIntegration.
