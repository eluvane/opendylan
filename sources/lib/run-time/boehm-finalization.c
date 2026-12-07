#include <gc/gc.h>

struct mps_finalization_entry {
  void *object;
  struct mps_finalization_entry *next;
};

static struct mps_finalization_entry *mps_finalization_queue = NULL;

#if defined(__GNUC__) && !defined(OPEN_DYLAN_TEST_FINALIZATION_LOCK)

static struct mps_finalization_entry *finalization_queue_head(void)
{
  /* Use the existing CAS where an atomic load could require libatomic. */
#if defined(__GCC_ATOMIC_POINTER_LOCK_FREE) && __GCC_ATOMIC_POINTER_LOCK_FREE == 2
  return __atomic_load_n(&mps_finalization_queue, __ATOMIC_ACQUIRE);
#else
  return __sync_val_compare_and_swap(&mps_finalization_queue, NULL, NULL);
#endif
}

static void enqueue_finalization(struct mps_finalization_entry *entry)
{
  do {
    entry->next = finalization_queue_head();
  } while (!__sync_bool_compare_and_swap(&mps_finalization_queue,
                                         entry->next, entry));
}

void *primitive_mps_finalization_queue_first(void)
{
  struct mps_finalization_entry *entry;

  do {
    entry = finalization_queue_head();
    if (entry == NULL)
      return NULL;
  } while (!__sync_bool_compare_and_swap(&mps_finalization_queue,
                                         entry, entry->next));
  return entry->object;
}

#else

static void *GC_CALLBACK enqueue_with_alloc_lock(void *data)
{
  struct mps_finalization_entry *entry = data;
  entry->next = mps_finalization_queue;
  mps_finalization_queue = entry;
  return NULL;
}

static void enqueue_finalization(struct mps_finalization_entry *entry)
{
  /* BDWGC releases the lock before invoking the finalizer. */
  GC_call_with_alloc_lock(enqueue_with_alloc_lock, entry);
}

static void *GC_CALLBACK dequeue_with_alloc_lock(void *data)
{
  struct mps_finalization_entry *entry = mps_finalization_queue;
  (void)data;
  if (entry == NULL)
    return NULL;
  mps_finalization_queue = entry->next;
  return entry->object;
}

void *primitive_mps_finalization_queue_first(void)
{
  return GC_call_with_alloc_lock(dequeue_with_alloc_lock, NULL);
}

#endif

static void GC_CALLBACK mps_finalization_proc(void *obj, void *data)
{
  struct mps_finalization_entry *entry = data;
  entry->object = obj;
  enqueue_finalization(entry);
}

void primitive_mps_finalize(void *obj)
{
  GC_register_finalizer(obj, mps_finalization_proc,
                        GC_MALLOC(sizeof(struct mps_finalization_entry)),
                        NULL, NULL);
}
