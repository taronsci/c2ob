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
    int value;
    struct Node *next;
};

int main(void){}
