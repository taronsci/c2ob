MODULE for;
IMPORT Out;
VAR
    total, j : LONGINT;
    iLoop: LONGINT;
    i : LONGINT;
    y, b : LONGINT;
    v, step: LONGINT;
    continue, break: BOOLEAN;

PROCEDURE test(): LONGINT;
CONST
    hello = 10;
VAR
    i : LONGINT;
BEGIN
    INC(j);
    Out.Int(j, 0); Out.Ln;
    RETURN j;
END test;

PROCEDURE Body(VAR i: LONGINT): BOOLEAN;
BEGIN
    IF 1 # 0 THEN
        RETURN FALSE; (* continue *)
    ELSIF 2 # 0 THEN
        IF 3 # 0 THEN
            RETURN FALSE; (* continue *)
        END;
        INC(i, 1);
    ELSIF 4 # 0 THEN
        RETURN TRUE; (* break *)
    ELSE
        INC(i, 2);
    END;

    INC(i, 3);

    RETURN FALSE;
END Body;

BEGIN
    j := 0;

    iLoop := 0;
    LOOP
        IF ~(i < test()) THEN EXIT END;
        iLoop := iLoop;
        INC(total);
        (* j := j << 4; *)
        INC(i);
    END;

    FOR iLoop := 0 TO (test() + iLoop) DO
        iLoop := 1;
        INC(total);
    END;


    i := 0;
    j := 5;
    total := 10;

    LOOP
        IF ~(total < 100) THEN EXIT END;
        total := total + i;
        INC(i);
    END;

    y := 5;
    b := 0;
    LOOP
        IF ~(i < 10) THEN EXIT END; (* ending condition *)

        IF i MOD 5 = 0 THEN
            y := y * 5;
            (* continue *)
        ELSIF (i = 9) OR ~ODD(i) THEN
            EXIT; (* break *)
        ELSIF y = 25 THEN
            y := y DIV 5; (* DIV - integer quotient, / - quotient *)
            INC(b);
        ELSE
            INC(b, 2);
            INC(b);
        END;

        (* if i want 'continue', then everything that would happen afterward must be in the other cases *)

        INC(i, 2);
        INC(j)
    END;


    step := 9;
    (* Oberon 2 *)
    FOR v := 0 TO step BY 1 DO

    END;

    (* is equivalent to *)

    (*
    temp := end; v := beg;
    IF step > 0 THEN
        WHILE v <= temp DO
            statements;
            v := v + step
        END
    ELSE
        WHILE v >= temp DO
            statements;
            v := v + step
        END
    END
    *)

    (* 1 *)
    LOOP
        IF ~(i < 10) THEN EXIT END;

        continue := FALSE;

        IF 1 # 0 THEN
            continue := TRUE; (* continue; *)
        ELSIF 2 # 0 THEN
            IF 3 # 0 THEN
                continue := TRUE; (* continue; *)
            END;

            IF ~continue THEN (* extra *)
                INC(i, 1);
            END;
        ELSIF 4 # 0 THEN
            EXIT; (* break *)
        ELSE
            INC(i, 2);
        END;

        IF ~continue THEN (* extra *)
            INC(i, 3);
        END;

        INC(i);
    END;

    (* 2 *)
    LOOP
        IF ~(i < 10) THEN EXIT END;

        continue := FALSE;

        IF 1 # 0 THEN
            (* continue; *)
        ELSIF 2 # 0 THEN
            IF 3 # 0 THEN
                (* continue; *)
            ELSE
                INC(i, 1);
                INC(i, 3); (* repetition *)
            END;
        ELSIF 4 # 0 THEN
            EXIT; (* break *)
        ELSE
            INC(i, 2);
            INC(i, 3); (* repetition *)
        END;

        INC(i);
    END;

    (* 3 *)
    break := FALSE;
    LOOP
        IF ~(i < 10) THEN EXIT END;
        LOOP
            IF 1 # 0 THEN
                EXIT; (* continue; *)
            ELSIF 2 # 0 THEN
                IF 3 # 0 THEN
                    EXIT; (* continue; *)
                END;

                INC(i, 1);
            ELSIF 4 # 0 THEN
                break := TRUE; (* break *)
                EXIT;
            ELSE
                INC(i, 2);
            END;

            INC(i, 3);

            EXIT;
        END;

        IF break THEN EXIT END;

        INC(i);
    END;

    (* 4 *)
    i := 0;
    LOOP
        IF ~(i < 10) THEN EXIT END;

        IF Body(i) THEN
            EXIT (* corresponds to break *)
        END;

        INC(i);
    END;


END for.
