long long int fibb(int n) {
    int fnow = 0, fnext = 1, tempf;
    n--;
    while(n > 0) {
        tempf = fnow + fnext;
        fnow = fnext;
        fnext = tempf;
        n--;
    }

    return fnext;
}
