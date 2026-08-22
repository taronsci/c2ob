int square(int x) {
    return x * x;
}

void doSth(char a, int b) {
    int g = b == 5 ? 7 : 6;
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

    doSth('a', 5);

    return 0;
}

int add(int a, int b) {
    int c = a + b;
    return c;
}
