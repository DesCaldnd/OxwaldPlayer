#include <cstdint>
#include <vector>

#include "oxw_native.h"
#include "test_runner.h"

namespace {

std::vector<int64_t> frags(int64_t d) {
  const int32_t n = oxw_fragment_offsets(d, OXW_FRAGMENT_MS, nullptr, 0);
  std::vector<int64_t> out(static_cast<std::size_t>(2 * n));
  CHECK_EQ(oxw_fragment_offsets(d, OXW_FRAGMENT_MS, out.data(), n), n);
  return out;
}

}  // namespace

TEST(fragments_long_track) {
  const auto f = frags(200000);  // 200 s: centres at 50 / 100 / 150 s
  CHECK_EQ(f.size(), 6u);
  CHECK_EQ(f[0], 45000);
  CHECK_EQ(f[1], 10000);
  CHECK_EQ(f[2], 95000);
  CHECK_EQ(f[4], 145000);
  CHECK_EQ(f[5], 10000);
}

TEST(fragments_short_tracks) {
  CHECK(frags(0).empty());
  CHECK(frags(-5).empty());
  auto f = frags(4000);  // shorter than one fragment: whole track
  CHECK_EQ(f.size(), 2u);
  CHECK_EQ(f[0], 0);
  CHECK_EQ(f[1], 4000);
  f = frags(15000);  // one centred fragment
  CHECK_EQ(f.size(), 2u);
  CHECK_EQ(f[0], 2500);
  CHECK_EQ(f[1], 10000);
  f = frags(25000);  // two fragments at 1/4 and 3/4
  CHECK_EQ(f.size(), 4u);
  CHECK_EQ(f[0], 1250);
  CHECK_EQ(f[2], 13750);
  f = frags(20000);
  CHECK_EQ(f[0], 0);
  CHECK_EQ(f[2], 10000);
  f = frags(30000);  // three, overlapping, all inside the track
  CHECK_EQ(f.size(), 6u);
  CHECK_EQ(f[0], 2500);
  CHECK_EQ(f[2], 10000);
  CHECK_EQ(f[4], 17500);
}

TEST(fragments_always_inside) {
  for (int64_t d = 1; d < 100000; d += 997) {
    const auto f = frags(d);
    for (std::size_t k = 0; k < f.size(); k += 2) {
      CHECK(f[k] >= 0);
      CHECK(f[k] + f[k + 1] <= d);
    }
  }
}

TEST(fragments_invalid_and_capacity) {
  CHECK_EQ(oxw_fragment_offsets(100000, 0, nullptr, 0), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fragment_offsets(100000, 10000, nullptr, -1), OXW_E_INVALID_ARG);
  int64_t buf[4] = {-1, -1, -1, -1};
  CHECK_EQ(oxw_fragment_offsets(100000, 10000, buf, 2), 3);
  CHECK_EQ(buf[0], -1);
}
