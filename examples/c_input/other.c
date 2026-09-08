struct Item1 {
    int value;
};

struct Container1 {
    struct Item1 *items;
};

int foo1(struct Container1 *container, int index) {
    return container->items[index].value;
}

struct Item2 {
    int *value;
};

struct Container2 {
    struct Item2 *items;
};

int foo2(struct Container2 *container, int index) {
    return *container->items[index].value;
}

struct Container3 {
    struct Item1 **items;
};

int foo3(struct Container3 *container, int index) {
    return container->items[index]->value;
    // return (*container->items[index]).value;
}

struct Container4 {
    struct Item2 **items;
};

int foo4(struct Container4 *container, int index) {
    return *(container->items[index])->value;
    // return *(*(container->items[index])).value;
}

int main(void) {
    // struct Item1 items[3] = {{10},{20},{30}};

    struct Item1 items[3];
    items[0].value = 10;
    items[1].value = 20;
    items[2].value = 30;

    struct Container1 container;
    container.items = items;

    int result = foo1(&container, 1);

    int x[4] = {0};
    int *j;
    int *p = &x[0];
    *p = 10;
    *j = *(p+2);
    *(p+2) = 5;

    return 0;
}
