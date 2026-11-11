double square(int x) {
    if (x == 0) {
        return x;
    }
    return x * x;
}

void do_sth(char a, int b) {
    char g = b == 5 ? 7 : 6;
    // int h = square(4) ? 4 : 1;
    int l = a ? 7 : 6;
    l = 3 ? 2 : 10;
    // g = (l == 10 ? 6 : 9) ? 2 : 10;
    char v = a + 5;
}

int add(int a, int b);

int main(void) {
    int a = 5;
    int b = add(a, 4);
    int c = square(b);
    int d = square(10);

    char e = 'b';
    int f = add(e, 4);
    int g = add('b', 4);

    char h = square(9);
    int i = 't';

    do_sth('a', 5);
    do_sth(48, square(2));

    h = square(9);

    int j[3] = {0, 'p', square(8)};

    return 0;
}

int add(int a, int b) {
    int c = a + b;
    return c;
}
