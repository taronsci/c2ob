enum Color {
    RED,
    GREEN,
    BLUE
};

int main(void)
{
    int total, j = 0;

    for (int i = 0; i < 5; i++) {
        total++;
    }

    int i;
    for (i = 0, j = 5, total = 9; i < 5; ++i)
        total += i;


    if (total > 3)
        total++;

    enum Color color = GREEN;

    switch (color) {
        case RED:
            total += 1;
            i--;
            break;
        case -1+2:
            total += 2;
            break;
        case BLUE:
            total += 3;
            break;
        default:
            total--;
    }

    char f = 'f';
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
            total = j++;
            i += 3;
            break;
        }
        default:
            i--;
    }

    int b = 0;
    while(b < 5) {
        i++;
        b += 1;
    }

    do
        i++;
    while(i < 10);

    do {
        i++;
        b += 1;
    } while(b < 10);

    for (int y = 5, b = 0; i < 10; i+=2, j++) { // this is newly declared b, it is different from b declared above
        if (i % 5 == 0) {
            continue;
        } else if (i == 9 || i % 2 == 0) {
            break;
        } else {
            b += 2;
        }
        b++;
    }

    return total;
}
