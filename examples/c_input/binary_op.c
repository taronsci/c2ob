char doNothing(int a, char b){return 0;}

int main(void) {
    int a = 3;
    int b = 5;

    int c = a + b;

    int d = a * b - 7;

    int e = a + (18 - 6) * b - 48 / (8 + 4);

    int f = 6 + 'c' - doNothing(5, 48) / 9;

    int p = a = 3; // need to generate a := 3 and p := 3
    return 0;
}
