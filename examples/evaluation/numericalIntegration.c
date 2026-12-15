#include <stdio.h>

double int_leftrect(double from, double to, double n, double (*func)())
{
   double h = (to-from)/n;
   double sum = 0.0, x;
   for(x=from; x <= (to-h); x += h)
      sum += func(x);
   return h*sum;
}

double int_rightrect(double from, double to, double n, double (*func)())
{
   double h = (to-from)/n;
   double sum = 0.0, x;
   for(x=from; x <= (to-h); x += h)
     sum += func(x+h);
   return h*sum;
}

double int_midrect(double from, double to, double n, double (*func)())
{
   double h = (to-from)/n;
   double sum = 0.0, x;
   for(x=from; x <= (to-h); x += h)
     sum += func(x+h/2.0);
   return h*sum;
}

double int_trapezium(double from, double to, double n, double (*func)())
{
   double h = (to - from) / n;
   double sum = func(from) + func(to);
   int i;
   for(i = 1;i < n;i++)
       sum = sum + 2.0*func(from + i * h);
   return  h * sum / 2.0;
}

double int_simpson(double from, double to, double n, double (*func)())
{
   double h = (to - from) / n;
   double sum1 = 0.0;
   double sum2 = 0.0;
   int i;

   double x;

   for(i = 0;i < n;i++)
      sum1 = sum1 + func(from + h * i + h / 2.0);

   for(i = 1;i < n;i++)
      sum2 = sum2 + func(from + h * i);

   return h / 6.0 * (func(from) + func(to) + 4.0 * sum1 + 2.0 * sum2);
}

// tes
double f3(double x)
{
  return x;
}

double f3a(double x)
{
  return x*x/2.0;
}

double f2(double x)
{
  return 1.0/x;
}

double f1(double x)
{
  return x*x*x;
}

double f1a(double x)
{
  return x*x*x*x/4.0;
}

// added for testing
static void test_function(double (*func)())
{
    double from = 0.0;
    double to = 1.0;
    double n = 1000.0;

    double left = int_leftrect(from, to, n, func);
    double right = int_rightrect(from, to, n, func);
    double midpoint = int_midrect(from, to, n, func);
    double trapezium = int_trapezium(from, to, n, func);
    double simpson = int_simpson(from, to, n, func);

    printf("  Left rectangles:  %.10f\n", left);
    printf("  Right rectangles: %.10f\n", right);
    printf("  Midpoint:         %.10f\n", midpoint);
    printf("  Trapezium:        %.10f\n", trapezium);
    printf("  Simpson:          %.10f\n\n", simpson);
}

int main() {
    test_function(f1);
    test_function(f1a);

    test_function(f2);

    test_function(f3);
    test_function(f3a);
}
