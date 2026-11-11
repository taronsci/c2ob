#include <stdio.h>
#include <stdlib.h>

int main(void) {
    long n = 5;
    char *h = "hello";

    int a = sizeof(int); // unknown unaryOp rhs lowering type: operation 'sizeof'
    int b = sizeof n;
    int c = sizeof(n + 1);
    // int d = _Alignof(int);

    // Allocate memory for 5 integers
    int *arr = (int *) malloc(n * sizeof(int));

    if (!arr) {
        // printf("Memory allocation failed\n");
        return 1;
    }

    // Fill the array
    arr++;
    for (int i = 0; i < n; i++) {
        // arr[i] = i + 1;
        *(arr + i) = i + 1;
        *(arr + i) = *(arr + i);
    }

    // Calculate the sum
    int sum = 0;
    for (int i = 0; i < n; i++) {
        // sum += *(arr + i);
        sum = sum + *(arr + i);
    }

    // printf("Sum: %d\n", sum);

    // Release the allocated memory
    free(arr);

    return 0;
}
