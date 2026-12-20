#include <stdint.h>
#include <sys/statvfs.h>
#include <sys/sysctl.h>
#include <unistd.h>

/*
 * Safe universal macOS implementation/stub for HL.dll's windowsplugin.dll P/Invokes.
 * Note: Mono strips ".dll" and loads libwindowsplugin.dylib automatically.
 */

int TraceRoute(void) { return 0; }
int hl_battery_is_charging(void) { return 1; }
void hl_board_info(void) {}

static uint64_t hl_disk_free_bytes(const char *path) {
  struct statvfs st;
  if (path && statvfs(path, &st) == 0) {
    return (uint64_t)st.f_bavail * (uint64_t)st.f_frsize;
  }
  return 0;
}

static uint64_t hl_disk_size_bytes(const char *path) {
  struct statvfs st;
  if (path && statvfs(path, &st) == 0) {
    return (uint64_t)st.f_blocks * (uint64_t)st.f_frsize;
  }
  return 0;
}

/* HL.Windows.PCSDKBridgeImpl declares both functions with 0 arguments. */
uint64_t hl_disk_free_size(void) { return hl_disk_free_bytes("/"); }
uint64_t hl_get_disk_size(void) { return hl_disk_size_bytes("/"); }

uint64_t hl_get_physical_memory(void) {
  uint64_t mem = 0;
  size_t len = sizeof(mem);
  if (sysctlbyname("hw.memsize", &mem, &len, NULL, 0) == 0) return mem;
  return 0;
}

uint64_t hl_get_available_memory(void) { return hl_get_physical_memory() / 2; }

float hl_get_battery_level(void) { return 1.0f; }

uint64_t hl_get_cpu_num(void) {
  long n = sysconf(_SC_NPROCESSORS_ONLN);
  return n > 0 ? (uint64_t)n : 1;
}

const char *hl_get_cpu_name(void) { return "Apple Silicon"; }
const char *hl_get_device_brand(void) { return "Apple"; }
const char *hl_get_os_build(void) { return "macOS"; }
const char *hl_get_os_name(void) { return "macOS"; }
const char *hl_get_os_version(void) { return "macOS"; }

int hl_is_network_connected(void) { return 1; }
int hl_read_from_registry(void) { return 0; }
int hl_write_to_registry(void) { return 0; }
void hl_register_battery_monitor(void) {}
void hl_unregister_battery_monitor(void) {}
void hl_register_network_monitor(void) {}
void hl_unregister_network_monitor(void) {}
