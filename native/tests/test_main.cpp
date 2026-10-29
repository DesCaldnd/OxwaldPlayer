#include <cstring>

#include "test_runner.h"

namespace oxwtest {
std::vector<TestCase>& registry() {
  static std::vector<TestCase> r;
  return r;
}
int g_failures = 0;
}  // namespace oxwtest

// Usage: oxw_native_tests [substring-filter]
int main(int argc, char** argv) {
  const char* filter = argc > 1 ? argv[1] : nullptr;
  int failed = 0, run = 0;
  for (const auto& t : oxwtest::registry()) {
    if (filter != nullptr && std::strstr(t.name, filter) == nullptr) continue;
    oxwtest::g_failures = 0;
    t.fn();
    ++run;
    std::printf("[%s] %s\n", oxwtest::g_failures == 0 ? " OK " : "FAIL", t.name);
    if (oxwtest::g_failures != 0) ++failed;
  }
  std::printf("%d/%d tests passed\n", run - failed, run);
  return failed == 0 && run > 0 ? 0 : 1;
}
