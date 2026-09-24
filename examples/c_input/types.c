typedef int anInteger;
typedef int (*Callback)(int);

enum Color {
    RED,
    GREEN = 5,
    BLUE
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
    anInteger number;
};

int main(void){}
