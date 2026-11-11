int main(void) {

    int i;
    int b = 0;

    while(b < 5) {
        if (b % 5 == 0) {
            continue;
        } else if (b == 9 || b % 2 == 0) {
            break;
        } else
            b += 2;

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

    return 0;
}
