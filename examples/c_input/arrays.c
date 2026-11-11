int a;
char b;
int array[2][2];
void (*proc)(int);
int *p;
char *word;
char *world = "world";

char static const ggg = 'd';

void array_parameter(int a[10], char h) { // this version doesn't enforce any requirement on the size
    a[0] = 42;
    h = 'g';
    *p = 5;
}

void static_array_parameter(int a[static 10]) { // this one doesn't either, it is mainly for the compiler: a promise that at least 10 elements will be present
    a[9] = 1;
}

void variable_length_array(int n) {
    int a[n]; // cannot do this in Oberon. It has to be on the heap
    a[n-1] = 5;
}

int main(void) {
    word = "hello";

    char arrayTwo[2][2] = {0};

    // array basics
    int a[5] = {1, 2, 3, 4};
    a[2] = 10;

    // multidimensional_arrays
    int matrix[3][4];
    matrix[1][2] = 7;

    //array decay
    int b[10];
    int *p = b;
    p++;
    p[5] = 1;

    //string array
    char s1[] = "hello";
    char *s2 = "world"; //rodata

    s1[0] = 'H';

    (void)s2;
}
