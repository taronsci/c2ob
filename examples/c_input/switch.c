#include <stdio.h>

enum Color {
    RED,
    GREEN,
    BLUE
};

int main(void) {

    int total, j = 5, i = 0;
    enum Color color = GREEN;


    switch (j == 5 ? ++j : total) {
        case 0:
            total -= total - 6;
            i--;
            break;
        case -1:
            total += j == 5 ? j : total; // refactor please? :(
            // total = total + j == 5 ? j : total;
            break;
        case 5:
            // printf("1. j is %d\n", j); // 6
            total *= j++;
            // total = total * j++
            // or
            // total = total * j
            // INC(j)
            break;
        case 6:
            // printf("2. j is %d\n", j);
            total += 3;
            // total = total + 3
            // or
            // INC(total, 3)
        default:
            total--;
    }
    // printf("j is %d\n", j); // 6

    switch (i++) {
        case 1:
            i--;
        case 2:
            i += 2;
            break;
        case 0:
            i++;
    }

    switch (color) {
        case RED:
            total += 1;
            i--;
            break;
        default:
            total--;
        case -1+2:
            total += 2;
            break;
        case BLUE:
            total += 3;
            break;
    }
//
//     /*
//         f : CHAR;
//         g : SHORTINT; (* this was char *)
//         g := -2
//         f := CHR(g);
//      */
    char f = -2;
    switch (f) {
        case 0:
            i += 2;
            j++;
        case 'f': {
            int h = 8;
            i += 1;
            j*=2;
        }
        break;
        case -2: {
            f += 1;
            total = j++;
            i += 3;
            // printf("hello\n");
            break;
        }
        default:
            i--;
    }

    // printf("%d\n", f);
    // printf("%c\n", f);
}
