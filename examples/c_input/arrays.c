void array_parameter(int a[10]) { // this version doesn't enforce any requirement on the size
    a[0] = 42;
}

void static_array_parameter(int a[static 10]) { // this one doesn't either, it is mainly for the compiler: a promise that at least 10 elements will be present
    a[9] = 1;
}

void variable_length_array(int n) {
    int a[n];
    a[n-1] = 5;
}
int foo() {
    int a;

    // if (a = 5) {
    //     return 2;
    // }
    // for (a < 5; a = 6; a++) {

    // }
    // switch (a = 5) {
    //     case 4-5:
    //         a = 6;
    //         break;
    // }
    return 1;
}

int main(void) {
    // array basics
    int a[5] = {1, 2, 3, 4, 5};
    a[2] = 10;

    // multidimensional_arrays
    int matrix[3][4];
    matrix[1][2] = 7;

    //array decay
    int b[10];
    int *p = b;
    p[5] = 1;

    //string array
    char s1[] = "hello";
    char *s2 = "world"; //rodata

    s1[0] = 'H';

    (void)s2;
}
