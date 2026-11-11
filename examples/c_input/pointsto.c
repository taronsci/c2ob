#include <stdio.h>
#include <stdlib.h>

struct Address {
    int street;
};

struct Person {
    char *name;
    int *age;
    int value;
    struct Address *address;
};

/* Global variables */
// int global_x = 10;
// int global_y = 20;
//
// int *global_ptr = &global_x;

/* --------------------------------------------------
   1. Basic pointer manipulation +++
   -------------------------------------------------- */

void basic_operations(void) {
    int a = 1;
    int b = 2;
    int c = 3;

    int *p = &a;
    int *q = &b;

    q = p;
    p = &c;

    *p = 100; // case 2
    *q = 200; // case 2

    int **pp = &p;
    // *pp = &b;
}

// /* --------------------------------------------------
//    2. Function taking pointers as arguments
//    -------------------------------------------------- */
//
// void swap_values(int *a, int *b) {
//     int temp = *a;
//     *a = *b;
//     *b = temp;
// }
//
// void redirect_pointer(int **p, int *target) {
//     *p = target;
// }
//
// void modify_pointer(int *p) {
//     int local = 42;
//     *p = local;
// }
//
// /* --------------------------------------------------
//    3. Function returning a pointer
//    -------------------------------------------------- */
//
// int *select_pointer(int *a, int *b, int condition) {
//     if (condition) {
//         return a;
//     }
//
//     return b;
// }
//
// /* Returns a pointer to a heap allocation */
// int *create_integer(int value) {
//     int *p = malloc(1*sizeof(int));
//
//     if (p) {
//         *p = value;
//     }
//
//     return p;
// }
//
// /* --------------------------------------------------
//    4. Pointer-to-pointer operations
//    -------------------------------------------------- */
//
// void pointer_to_pointer(void) {
//     int x = 10;
//     int y = 20;
//
//     int *p = &x;
//     int *q = &y;
//
//     int **pp = &p;
//
//     *pp = q;
//
//     // int ***ppp = &pp;
//
//     // **ppp = &x;
// }
//
// /* --------------------------------------------------
//    5. Heap allocation and aliases
//    -------------------------------------------------- */
//
// void heap_operations(void) {
//     int *p = malloc(1*sizeof(int));
//     int *q = malloc(1*sizeof(int));
//
//     // if (!p || !q) {
//         // free(p);
//         // free(q);
//         // return;
//     // }
//
//     *p = 10;
//     *q = 20;
//
//     int *r = p;
//     int *s = q;
//
//     r = s;
//
//     // int **pp = &r;
//     // *pp = p;
//
//     free(q);
//     free(p);
// }
//
// /* --------------------------------------------------
//    6. Arrays and pointer arithmetic
//    -------------------------------------------------- */
//
void array_operations(void) {
    int arr[5] = {1, 2, 3, 4, 5};

    // int *p = arr;
    int *q = &arr[2];

    *q = 100;
//
//     p++;
//     q--;
//
//     *p = 100;
//
//     int *end = arr + 5;
//
//     (void)end;
}
//
// /* --------------------------------------------------
//    7. Conditional pointer assignments
//    -------------------------------------------------- */
//
// void conditional_assignments(int condition) {
//     int a = 10;
//     int b = 20;
//     int c = 30;
//
//     int *p;
//
//     if (condition) {
//         p = &a;
//     } else {
//         p = &b;
//     }
//
//     if (condition > 1) {
//         p = &c;
//     }
// }
//
// /* --------------------------------------------------
//    8. Structures containing pointers
//    -------------------------------------------------- */
//
// struct Node {
//     int value;
//     struct Node *next;
// };
//
// void linked_list_operations(void) {
//     struct Node a = {1, NULL};
//     struct Node b = {2, NULL};
//     struct Node c = {3, NULL};
//
//     a.next = &b;
//     b.next = &c;
//
//     struct Node *head = &a;
//     struct Node *current = head;
//
//     current = current->next;
//     current->next = &a;
// }
//
// /* --------------------------------------------------
//    9. Function pointers
//    -------------------------------------------------- */
//
// int increment(int x) {
//     return x + 1;
// }
//
// int decrement(int x) {
//     return x - 1;
// }
//
// void function_pointer_operations(void) {
//     int (*operation)(int);
//
//     operation = increment;
//     int a = operation(10);
//
//     operation = decrement;
//     int b = operation(10);
//
//     (void)a;
//     (void)b;
// }
//
// /* --------------------------------------------------
//    10. Pointer arrays
//    -------------------------------------------------- */
//
// void pointer_array_operations(void) {
//     int a = 1;
//     int b = 2;
//     int c = 3;
//
//     int *array[3];
//
//     array[0] = &a;
//     array[1] = &b;
//     array[2] = &c;
//
//     int **p = array;
//
//     // p++;
//     // *p = &a;
// }
//
// /* --------------------------------------------------
//    11. Global and local pointer interactions
//    -------------------------------------------------- */
//
// void global_operations(void) {
//     int local = 50;
//
//     global_ptr = &local;
//
//     int *p = global_ptr;
//
//     *p = 99;
// }


struct Node {
    int value;
    int *reference;
};

struct Container{
    struct Node *node; // this should be ARRAY OF POINTER TO NodeDesc?
    int value;
};

void test_gpt() {
    struct Node nodes[3];

    nodes[0].value = 10;
    nodes[1].value = 20;
    nodes[2].value = 30;

    nodes[0].reference = &nodes[1].value;
    nodes[1].reference = &nodes[2].value;

    struct Container container;

    container.node = &nodes[0]; // container.node^ := nodes[0];
    container.value = 40;

    // Pointer to a struct field
    int *p1 = &container.node->value;

    // Pointer to a field reached through an array of structs
    int *p2 = &nodes[1].value;

    // Pointer obtained from another struct's pointer field
    int *p3 = nodes[0].reference;

    // Pointer to a field reached through a pointer stored in a struct
    int *p4 = &container.node->reference[1];

    container.node->reference = &container.node->reference[2];

    // Pointer to a regular struct field
    int *p5 = &container.value;

    // Aliasing: p6 and p1 point to the same integer
    int *p6 = p1;

    // Reassign pointer to a different struct field
    p1 = &nodes[2].value;

    // Dereference and assign
    *p1 = 100;
    *p2 = 200;
    *p3 = 300;

    // Change the pointer stored inside a struct
    nodes[0].reference = &container.value;

    // Dereference the updated pointer
    *nodes[0].reference = 400;

    // Access through a chain of struct pointers
    int *p7 = &container.node->reference[0]; // check that & is not a SYSTEM.ADDRESS

    // Reassign pointer through another struct field
    p7 = nodes[1].reference;

    *p7 = 500;

    // Pointer arithmetic on an array of structs
    struct Node *nodeptr = nodes;
    nodeptr++;

    // Pointer to a field of the second struct
    int *p8 = &nodeptr->value;

    *p8 = 600;

    // Pointer reassignment and dereferencing
    int *p9 = p8;
    p9 = &nodes[0].value;

    int result = *p9;
}

void test_my() {
    int *p1 = malloc(sizeof(int));
    int *p2 = malloc(5);

    p2++;

    int d = *p2;

    int arr[4];

    int *pointer = &d;
    pointer++; // incorrect
    arr[2] = *pointer;      // 1418

    pointer = arr;
    pointer++;
    d = *pointer; // d = arr[1]

    struct Person persons[2];
    int *test = &persons[0].value;
    // test++;   // "i beleive there is undefined arithmetic..."
    // (*test)++; // "This operation is not supported"
    // ++*test; // should become: persons[0].value++ :not implemented "++*test; where test is a..."

    *test = 200;      // case 3
    *test = *test + 1;

    int *test2 = persons[0].age;    // &persons[0].age; when age is ptr gives weird result in clang output
    test2++; // this is ok
    *test2 = 10;

    int y = *pointer;
    *test = *pointer; // case 3       // person.value = d[1]

    pointer--;
    *pointer = 40;

    struct Person *personptr = malloc(20);// add comment
    int *val_ptr = &personptr->value;
    *val_ptr = 100;                  // case 4

    // val_ptr = func(val_ptr)
    // check inside function to see if it is possible to make it VAR

    struct Person *ptr = &persons[0];
    ptr++;
    int *val = &ptr->value; // persons[1].value
    // val++; // not good "pointer arithmetic for this variable"
    *val = 10; // persons[1].value          // case 3

    d = *val; // non heap

    struct Person person;
    struct Person *ptrP = &person;
    ptrP++; // incorrect
    int *valP = &ptrP->value;
    *valP = 44;

    ptrP--;

    int h = *valP;

    struct Address *ptrAdd = persons[0].address; // need to do NEW for this + dereference: this is not registered => aritmetic throws error
    // ptrAdd++;
    int *strVal = &ptrAdd->street;
    *strVal = 300;
}

int return1() {
    return 1;
}

void ptrArithTest() {
    struct Container container;

    unsigned int g = 3;

    int *p2 = malloc(100 * sizeof(int));

    g = 4;

    p2 += 2;
    *p2 = 2; // p2[2] := 2;

    // p2 -= 10;
    // *p2 = 6;

    int arr[20];
    int *ptr = arr;

    ptr += 10; // if non-constant then will not work

    *ptr = 100;
    g = *(ptr + 1);
    ptr++;
    g += *(ptr + 2);

/*                  Not allowed
    p2 += g;
    *p2 = 1; // p2[3] := 1;
    p2 += (6 + 7);
    *p2 = 3;

    p2 -= container.value;
    *p2 = 4; // p2[g + 2 + -container.value] := 4;

    p2 -= return1();
    *p2 = 5; // p2[g + 2 + -container.value + -return1()] := 5;

    p2 += *p2;
    *p2 = 6; // p2[g + 2 + -container.value + -return1() + p2[g + 2 + -container.value + -return1()] := 6;
*/

    int f = *p2;
    int *p4 = &container.node->reference[0];
    p4 += 2;

    struct Node nodes[3];
    nodes[0].reference++;
    nodes[0].reference += 5;
}


int main(void) {
    struct Node nodes[3];
    struct Container container;
    // container.node++;
    container.node = &nodes[0]; // container.node^ := nodes[0];
    container.value = 40;

    struct Node *nodePtr = &nodes[1];

    *nodePtr = nodes[2];

    char *str = "world";
    str = "hello";

    int *i;

    int h = *i;
    printf("%d", h);

    int a;
    a = h++;

    int var = 1;

    int *ptr = &var;
    ptr++;

    // *ptr = h++;


    *ptr = 6;

    int *pointer = ptr;

    *pointer = 10;

    int *g = malloc(5 * sizeof(int));
    g = malloc(6 * sizeof(int));

    g++;

    *g = 5;

    int *test = g;

    test++;
    *test = 10;

    *g = 6;

    *g = 10 + 7;


//     char *str = "ffffff";
//
//     int stack_a = 10;
//     int stack_b = 20;
//     int stack_c = 30;
//
//     struct Person person;
//     person.name = "Taron";
//     person.age = &stack_c;
//
//     /* Stack pointers */
//     int *p1 = &stack_a; // this
//     int *p2 = &stack_b; // this
//
//     /* Heap pointers */
//     int *p3; // = malloc(1*sizeof(int)); // didnt work without 1 * for some reason..
//     p3 = malloc(1*sizeof(int));
//     int *p4 = malloc(5 * sizeof(int));
//
//     if (!p3 || !p4) {
//         free(p3);
//         free(p4);
//         return 1;
//     }
//
//     *p3 = 100;
//     p4[0] = 200;
//
//     /* Aliasing */
//     int *p5 = p1; // this
//     p5 = p2; // this
//
//     /* Pointer-to-pointer */
//     int **pp = &p1;
//     // *pp = &stack_c; // not working
//
//     /* Function calls with pointers */
//     swap_values(p1, p2);
//
//     redirect_pointer(&p1, p3);
//
//     modify_pointer(p2);
//
//     /* Function returning a pointer */
//     int *p6 = select_pointer(p1, p2, 1);
//
//     int *p7 = create_integer(500);
//
//     /* Heap pointer alias */
//     int *p8 = p3;
//
//     p8 = p4;
//
//     /* Conditional assignment */
//     if (stack_a > 0) {
//         p1 = p3;
//     } else {
//         p1 = p4;
//     }
//
//     /* Pointer arithmetic */
//     int *p9 = p4 + 2;
//
//     *p9 = 300;
//
//     /* Global pointer */
//     global_ptr = p1;
//
//     /* More function calls */
//     basic_operations();
//     pointer_to_pointer();
//     heap_operations();
//     array_operations();
//     conditional_assignments(1);
//     linked_list_operations();
//     function_pointer_operations();
//     pointer_array_operations();
//
//     /* Use pointers */
//     printf("%d\n", *p1);
//     printf("%d\n", *p2);
//     printf("%d\n", *p6);
//     printf("%d\n", *p7);
//     printf("%d\n", *p8);
//
//     /* Clean up */
//     free(p3);
//     free(p4);
//     free(p7);

    return 0;
}
