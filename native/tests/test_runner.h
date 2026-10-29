// Tiny self-registering test runner (no external test framework).
#ifndef OXW_TEST_RUNNER_H
#define OXW_TEST_RUNNER_H

#include <cmath>
#include <cstdio>
#include <functional>
#include <string>
#include <vector>

namespace oxwtest {

struct TestCase {
  const char* name;
  std::function<void()> fn;
};

std::vector<TestCase>& registry();
extern int g_failures;  // failed checks in the current test

struct Registrar {
  Registrar(const char* name, std::function<void()> fn) { registry().push_back({name, std::move(fn)}); }
};

}  // namespace oxwtest

#define OXW_CONCAT_(a, b) a##b
#define OXW_CONCAT(a, b) OXW_CONCAT_(a, b)
#define TEST(name)                                                                       \
  static void OXW_CONCAT(test_, name)();                                                 \
  static ::oxwtest::Registrar OXW_CONCAT(reg_, name)(#name, &OXW_CONCAT(test_, name));   \
  static void OXW_CONCAT(test_, name)()

#define CHECK(cond)                                                                      \
  do {                                                                                   \
    if (!(cond)) {                                                                       \
      std::fprintf(stderr, "  %s:%d: CHECK(%s) failed\n", __FILE__, __LINE__, #cond);    \
      ++::oxwtest::g_failures;                                                           \
    }                                                                                    \
  } while (0)

#define CHECK_EQ(a, b)                                                                   \
  do {                                                                                   \
    const auto va_ = (a);                                                                \
    const auto vb_ = (b);                                                                \
    if (!(va_ == vb_)) {                                                                 \
      std::fprintf(stderr, "  %s:%d: CHECK_EQ(%s, %s) failed: %lld vs %lld\n", __FILE__, \
                   __LINE__, #a, #b, (long long)va_, (long long)vb_);                    \
      ++::oxwtest::g_failures;                                                           \
    }                                                                                    \
  } while (0)

#define CHECK_NEAR(a, b, tol)                                                            \
  do {                                                                                   \
    const double va_ = (a);                                                              \
    const double vb_ = (b);                                                              \
    if (!(std::fabs(va_ - vb_) <= (tol))) {                                              \
      std::fprintf(stderr, "  %s:%d: CHECK_NEAR(%s, %s) failed: %.9g vs %.9g (tol %g)\n", \
                   __FILE__, __LINE__, #a, #b, va_, vb_, (double)(tol));                 \
      ++::oxwtest::g_failures;                                                           \
    }                                                                                    \
  } while (0)

#endif  // OXW_TEST_RUNNER_H
