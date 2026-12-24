import Accelerate
import Foundation

struct Frame {
  let peak: Peak
  let impact: Int
}
let fft = vDSP_create_fftsetup(10, FFTRadix(kFFTRadix2))!
let hann = (0..<1024).map { Float(0.5 - 0.5 * cos(Double($0) * 2 * Double.pi / 1024)) }
func spectrum(_ p: UnsafePointer<Float>, _ rate: Double) -> Frame {
  var a = Array(repeating: Float(0), count: 1024)
  var b = a
  vDSP_vmul(p, 1, hann, 1, &a, 1, 1024)
  a.withUnsafeMutableBufferPointer { x in
    b.withUnsafeMutableBufferPointer { y in
      var z = DSPSplitComplex(realp: x.baseAddress!, imagp: y.baseAddress!)
      vDSP_fft_zip(fft, &z, 1, 10, FFTDirection(FFT_FORWARD))
    }
  }
  var best: Float = 0
  var sum: Float = 0
  var k = 0
  let lo = Int(ceil(15000 * 1024 / rate))
  let hi = min(512, Int(23000 * 1024 / rate))
  for i in lo..<hi {
    let power = a[i] * a[i] + b[i] * b[i]
    sum += power
    if power > best {
      best = power
      k = i
    }
  }
  var impact: Float = 0
  for i in 43..<171 { impact = max(impact, a[i] * a[i] + b[i] * b[i]) }
  return Frame(
    peak: (
      Int(Double(k) * rate / 1024), Int(10 * log10(max(1e-16, best / 65536))),
      Int(10 * log10(max(1, best * Float(hi - lo) / max(sum, 1e-16))))
    ), impact: Int(10 * log10(max(1e-16, impact / 65536))))
}

struct Window {
  var carry = [Float]()
  mutating func process(_ samples: [Float]) -> [Frame] {
    carry += samples
    var result = [Frame]()
    var i = 0
    carry.withUnsafeBufferPointer { p in
      while i + 1024 <= p.count {
        result.append(spectrum(p.baseAddress! + i, 48000))
        i += 96
      }
    }
    carry.removeFirst(i)
    return result
  }
}
