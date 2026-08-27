MODULE strings;
CONST
    s2 = "world";
VAR
    s1: ARRAY 6 OF CHAR;
BEGIN
    (* s1 := "hello"; *)
    COPY("hello", s1);
END strings;
