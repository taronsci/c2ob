struct P {
    int c;
    int b[3];
};

struct N {
    double a;
    int b;
    struct P p;
    char c[5];
};

struct Container1 {
    struct P *items;
};

int foo1(struct Container1 *container, int index) {
    return container->items[index].c;
}

enum Color {
    GREEN
};

int main(void) {
    static int i;
    int j;

    char ch;
    int a = 5, b = -6;

    int c = a + 10;

    int g[c];

    struct N n;
    //     = {
    //     .b = 5,
    //     .c = {
    //         [2] = 'c'
    //     }
    // };
    n.b = c;
    n.a = 5.5;
    n.c[0] = 'a';

    n.p.c = n.a;
    n.p.b[0] = n.c[0];

    struct P p[2];
    p[0].c = 1;
    p[1].b[0] = 5 + 6;

    enum Color color = GREEN;

    int arr[5] = {1, 2, 3, 4};
    arr[4] = 10;

    int matrix[3][4];
    matrix[1][2] = 7;

    float f = 4.5;
    float fl = 4.5f;
    double db = 5.4;

    char s1[] = "hello";
    char *s2 = "world"; //rodata

    double no_cast = a;
    double cast = (double) a;

    long l = 4;
    long lo = 4l;
    short s = 3;
    unsigned int ui = 400u;
    unsigned long ul = 5000ul;
    long long ll = 5ll;
    long double ld = 10.5l; // integer_literal when 10, float_literal when 10.5

    int e = (i = 6);
    int o = i = 5;
    c = i = (5 + 6);

    int cube[3][2][1] = {};
    cube[0][0][0] = 1;

    int fp = -(4 - 5);
    int fe = -(3 - 8) * 7;

    (c) = 5;

    return 0;
}
