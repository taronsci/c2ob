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
    for (i = 0; i < 5; ++i)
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
    }

    return total;
}
