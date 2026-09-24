MODULE typescorrect;
CONST
    RED = 1;
    GREEN = 2;
    BLUE = 10;
TYPE
    ulong* = LONGINT; (* not sure about type *)
    Color* = LONGINT;

    (* Callback = PROCEDURE(INTEGER): INTEGER; *)

    Point = RECORD
        x : INTEGER;
        y : INTEGER;
    END;

    (* not sure about union *)

    Node = POINTER TO NodeDesc;
    NodeDesc = RECORD
        id: INTEGER;
        value: INTEGER;
        next: Node;
        point: Point;
        color: Color;
        number: ulong;
    END;

BEGIN
END typescorrect.
