// Small radix-2 FFT used by the mel front-end (double precision, no dependencies).
#ifndef OXW_FFT_H
#define OXW_FFT_H

#include <complex>
#include <cstddef>
#include <vector>

namespace oxw {

// In-place iterative radix-2 complex FFT of a fixed power-of-two size (forward, no scaling).
class ComplexFft {
 public:
  explicit ComplexFft(std::size_t n);
  std::size_t size() const { return n_; }
  void forward(std::complex<double>* data) const;

 private:
  std::size_t n_;
  std::vector<std::size_t> bitrev_;
  std::vector<std::complex<double>> twiddle_;  // exp(-2*pi*i*k/n), k < n/2
};

// Real FFT of size n (power of two, >= 4) computed through one complex FFT of size n/2.
// Output: n/2 + 1 bins X[0..n/2] (forward, no scaling).
class RealFft {
 public:
  explicit RealFft(std::size_t n);
  std::size_t size() const { return n_; }
  // `scratch` must hold n/2 elements, `out` n/2 + 1.
  void forward(const double* in, std::complex<double>* scratch, std::complex<double>* out) const;

 private:
  std::size_t n_;
  ComplexFft half_;
  std::vector<std::complex<double>> twiddle_;  // exp(-2*pi*i*k/n), k <= n/2
};

}  // namespace oxw

#endif  // OXW_FFT_H
