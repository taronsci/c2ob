MODULE results;
PROCEDURE gcd(u : LONGINT; v : LONGINT) : LONGINT;
VAR
ret: LONGINT;
BEGIN
	IF v # 0 THEN
	ret := gcd(v, u MOD v);
ELSE
	ret := u;
END;
	RETURN ret;
END gcd;

END results.
