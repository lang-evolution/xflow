int array[10];

int sum() {
   unsigned sum = 0; 

   for (unsigned i = 0; i < 10; i++) {
       __CPROVER_assert(i != 5, "i is not 100");
       sum += array[i];
   }

   return sum;
}
