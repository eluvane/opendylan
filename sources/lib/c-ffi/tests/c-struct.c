#include <stddef.h>

#if defined(_MSC_VER)
#define ALIGNMENT_OF(type) __alignof(type)
#else
/* The member offset works in C modes that predate _Alignof. */
#define ALIGNMENT_OF(type) offsetof(struct { char prefix; type value; }, value)
#endif

typedef struct sub
{
  unsigned long slot_1;
  unsigned long *slot_2;
} minimal;

typedef struct max
{
  minimal max_1;
  unsigned char max_2;
  minimal max_3[7];
  signed max_4:4;
  unsigned max_5:12;
  unsigned char max_6;
  unsigned char *max_7;
} maximal;

typedef union
{
  minimal item;
  unsigned char tag;
} metadata_union;

typedef struct
{
  unsigned char tag;
  minimal item;
  minimal items[2];
} nested_aggregate;

typedef struct recursive_aggregate
{
  unsigned char tag;
  struct recursive_aggregate *next;
} recursive_aggregate;

#pragma pack(push, 1)
typedef struct
{
  unsigned char tag;
  unsigned long value;
} packed_aggregate;
#pragma pack(pop)

/*
 * check struct sizes
 */

size_t struct_minimal_size()
{
  return sizeof(minimal);
}

size_t struct_minimal_alignment(void)
{
  return ALIGNMENT_OF(minimal);
}

size_t struct_maximal_size()
{
  return sizeof(maximal);
}

int struct_incr_max_4(maximal *m, int i)
{
  return m->max_4 += i;
}

unsigned struct_incr_max_5(maximal *m, unsigned u)
{
  return m->max_5 += u;
}

void union_metadata_layout(size_t *size, size_t *alignment)
{
  *size = sizeof(metadata_union);
  *alignment = ALIGNMENT_OF(metadata_union);
}

void struct_nested_layout(size_t *size, size_t *alignment, size_t *item_offset,
                          size_t *array_offset, size_t *second_item_offset)
{
  *size = sizeof(nested_aggregate);
  *alignment = ALIGNMENT_OF(nested_aggregate);
  *item_offset = offsetof(nested_aggregate, item);
  *array_offset = offsetof(nested_aggregate, items);
  *second_item_offset = *array_offset + sizeof(minimal);
}

void struct_recursive_layout(size_t *size, size_t *alignment)
{
  *size = sizeof(recursive_aggregate);
  *alignment = ALIGNMENT_OF(recursive_aggregate);
}

void struct_packed_layout(size_t *size, size_t *alignment, size_t *value_offset)
{
  *size = sizeof(packed_aggregate);
  *alignment = ALIGNMENT_OF(packed_aggregate);
  *value_offset = offsetof(packed_aggregate, value);
}
