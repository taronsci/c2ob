#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int total, j = 0;

    // int *m = (int*) malloc(5 * sizeof(int));

    // printf("aaa %d %d %d %s", 5,5,5,"aaa");

    for (int i = 0; i < total; i++) {
        if (i == 8) {
            continue;
        }
        if (i == 1) {
            break;
        }

        i = i;
        total++;
        j <<= 4;
    }

    for (int i = 0, j = 5, total = 10; !(total >= 100); i++, total++)
        total += i;

    int i;
    for (i = 0, j = 5; !(total++ >= 100); i++)
        total += i;


    for (int y = 5, b = 0; i < total; i+='f', j++) { // this is newly declared b, it is different from b declared above
        if (i % 5 == 0) {
            y *= 5;
            continue;
        } else if (i == 9 || i % 2 == 0) {
            break;
        } else if (y == 25) {
            y /= 5;
        } else
            b += 2;

        b++;
    }

    for (int i = 0; i < 10; i++) {
        if (i == 5) {
            continue;
        }
    }

    for (int i = 0; i < 10; i++) {
        // skipRest = false
        if (1) {
            continue; // skipRest = true
        } else if (2) {
            if (3) {
                continue; // skipRest = true
            }
            i+=1;
        } else {
            i+=2;
        }

        // if !(skipRest) {
        i+=3;
        // }
    }


    return 0;
}
