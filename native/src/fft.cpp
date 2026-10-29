#include "fft.h"

#include <cmath>

namespace oxw {

namespace {
constexpr double kPi = 3.14159265358979323846;
}

ComplexFft::ComplexFft(std::size_t n) : n_(n), bitrev_(n), twiddle_(n / 2) {
  std::size_t bits = 0;
  while ((std::size_t{1} << bits) < n) ++bits;
  for (std::size_t i = 0; i < n; ++i) {
    std::size_t r = 0;
    for (std::size_t b = 0; b < bits; ++b) r |= ((i >> b) & 1u) << (bits - 1 - b);
    bitrev_[i] = r;
  }
  for (std::size_t k = 0; k < n / 2; ++k) {
    const double a = -2.0 * kPi * static_cast<double>(k) / static_cast<double>(n);
    twiddle_[k] = {std::cos(a), std::sin(a)};
  }
}

void ComplexFft::forward(std::complex<double>* data) const {
  for (std::size_t i = 0; i < n_; ++i) {
    const std::size_t r = bitrev_[i];
    if (r > i) std::swap(data[i], data[r]);
  }
  for (std::size_t len = 2; len <= n_; len <<= 1) {
    const std::size_t half = len / 2;
    const std::size_t step = n_ / len;
    for (std::size_t start = 0; start < n_; start += len) {
      for (std::size_t k = 0; k < half; ++k) {
        const std::complex<double> t = twiddle_[k * step] * data[start + k + half];
        data[start + k + half] = data[start + k] - t;
        data[start + k] += t;
      }
    }
  }
}

RealFft::RealFft(std::size_t n) : n_(n), half_(n / 2), twiddle_(n / 2 + 1) {
  for (std::size_t k = 0; k <= n / 2; ++k) {
    const double a = -2.0 * kPi * static_cast<double>(k) / static_cast<double>(n);
    twiddle_[k] = {std::cos(a), std::sin(a)};
  }
}

void RealFft::forward(const double* in, std::complex<double>* z, std::complex<double>* out) const {
  const std::size_t m = n_ / 2;
  for (std::size_t i = 0; i < m; ++i) z[i] = {in[2 * i], in[2 * i + 1]};
  half_.forward(z);
  // Split the packed spectrum: E[k] = (Z[k] + conj Z[m-k]) / 2, O[k] = (Z[k] - conj Z[m-k]) / 2i.
  for (std::size_t k = 0; k <= m; ++k) {
    const std::complex<double> a = z[k == m ? 0 : k];
    const std::complex<double> b = std::conj(z[(m - k) % m]);
    const std::complex<double> e = 0.5 * (a + b);
    const std::complex<double> d = a - b;
    const std::complex<double> o(0.5 * d.imag(), -0.5 * d.real());  // (a - b) / 2i
    const std::complex<double> w = twiddle_[k];
    out[k] = {e.real() + w.real() * o.real() - w.imag() * o.imag(), e.imag() + w.real() * o.imag() + w.imag() * o.real()};
  }
}

}  // namespace oxw
