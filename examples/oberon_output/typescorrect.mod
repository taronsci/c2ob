MODULE typescorrect;
CONST (* should enum be done like this? *)
    RED = 1;
    GREEN = 2;
    BLUE = 10;
TYPE
    ulong = LONGINT; (* not sure about type *)

    (* Callback = PROCEDURE(INTEGER): INTEGER; *)

    Point = RECORD
        x : INTEGER;
        y : INTEGER;
    END;

    (* not sure about union *)

    NodePtr = POINTER TO Node;
    Node = RECORD
        id: INTEGER; (* const? *)
        value: INTEGER;
        next: NodePtr;
        point: Point;
        color: INTEGER;
        number: ulong;
    END;

BEGIN
END typescorrect.
