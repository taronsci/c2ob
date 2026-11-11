#include <stdio.h>

static const int answer = 42;
volatile int counter = 0;

int global = 10;

void basic_pointers() {
    int x = 42;
    int *p = &x;
    // int *c = x+1;
    // int *m = -x;

    // int *g;
    // printf("%p\n", g);
    // *g = x;
    // printf("%d\n", *g);

    // printf("%d\n", *p); // gives value at p: 42
    // printf("%p\n", p); // gives address of p: 0x7ff7b1e8276c
    // printf("%d\n", p); // undefined: -1329387668

    // printf("Printing c");
    // printf("%p\n", c); // gives 0x2b <=> 43 : print address
    // printf("Printin C*");
    // printf("%d\n", *c); // gives seg fsault: go to address 42 and read sth

    *p = 100;
}

void pointer_arithmetic() {
    int arr[5] = {1, 2, 3, 4, 5};
    int *p = arr;

    p++;
    *(p + 2) = 99; // type is int*
    *(p) = 98;

    int g = *(p + 4);

    // printf("%d\n", *(p + 2));
    // printf("%d\n", *p);
}

void pointer_to_pointer() {
    int x = -5;
    int *p = &x;
    int **pp = &p;

    **pp = 20;
    // *pp = 10;

    // printf("%d\n", **pp); // this will segfault if the above line runs
}

/*
void void_pointer() {
    int x = 123;
    void *p = &x;

    int *q = p;
    *q = 456;

    // printf("%d\n", x);
}
*/

void const_pointers() {
    int x = 1;
    const int *p = &x; // pointer to contant int: can change where p points to, but cannot change value through p
    int *const q = &x; // constant pointer to int: cannot change where q points, but chan change value through q

    int g = 2;
    p = &g;
    // *p = 2;   // invalid

    *q = 3;

    // printf("%d\n", *p);
    // printf("%d\n", *q);
}

int abs(int num) {
    return num < 0 ? -num : num; // unknown rhs lowering type RHS(nodes.Conditional{
}

void function_pointer() {
    int (*fp)(int);

    fp = abs;

    int r = fp(-5);
    (void)r;
}

void pointer_comparison() {
    int a[4];
    int *p = &a[0];
    int *q = &a[3];

    if (p < q)
        *p = 1;
}

void pointer_aliasing(int *a, int *b) {
    *a = *b;
    *a = *(b + 5);

    *a = 10;
    *b = 20;
}

int main(void) {
    basic_pointers();
    // int g = 10;
//
    // int *p;
    // *p = 10;
    // pointer_aliasing(&g, p);

    return 0;
}
