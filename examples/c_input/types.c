typedef unsigned long ulong;
typedef int (*Callback)(int);

enum Color {
    RED = 1,
    GREEN,
    BLUE = 10,
};

struct Point {
    int x;
    int y;
};

union Number {
    int i;
    float f;
};

struct Node {
    const int id;
    int value;
    struct Node *next;
    struct Point point;
    enum Color color;
    ulong number;
};

int main(void){}
