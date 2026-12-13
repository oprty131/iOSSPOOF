#include <stdbool.h>
#include <stddef.h>
#include <stdint.h> // Fix: Added for intptr_t

struct rebinding {
  const char *name;
  void *replacement;
  void **replaced;
};

int rebind_symbols(struct rebinding rebindings[], size_t rebindings_nel);
int rebind_symbols_image(void *header, intptr_t slide, struct rebinding rebindings[], size_t rebindings_nel);
