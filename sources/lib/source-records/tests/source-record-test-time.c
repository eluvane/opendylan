#ifdef _WIN32
#include <sys/utime.h>
#else
#include <utime.h>
#endif

int source_record_test_set_mtime(const char *path)
{
#ifdef _WIN32
  struct _utimbuf times = { 946684800, 946684800 };
  return _utime(path, &times);
#else
  struct utimbuf times = { 946684800, 946684800 };
  return utime(path, &times);
#endif
}
