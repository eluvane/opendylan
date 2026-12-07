#include <assert.h>
#include <gc/gc.h>

#include "../boehm-finalization.c"

static void *enqueue_registered_finalizer(void)
{
  void *object = GC_MALLOC(1);
  GC_finalization_proc finalize = NULL;
  void *data = NULL;

  assert(object != NULL);
  primitive_mps_finalize(object);
  GC_register_finalizer(object, NULL, NULL, &finalize, &data);
  assert(finalize != NULL && data != NULL);
  finalize(object, data);
  return object;
}

int main(void)
{
  void *first;
  void *second;

  GC_INIT();
  assert(primitive_mps_finalization_queue_first() == NULL);
  first = enqueue_registered_finalizer();
  second = enqueue_registered_finalizer();
  assert(first != second);
  assert(primitive_mps_finalization_queue_first() == second);
  assert(primitive_mps_finalization_queue_first() == first);
  assert(primitive_mps_finalization_queue_first() == NULL);
  return 0;
}
