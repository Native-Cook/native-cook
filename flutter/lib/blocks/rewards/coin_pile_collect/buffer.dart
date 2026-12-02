import 'dart:typed_data';

/// The reference's flat Double arrays, indexed by Double as the RN source does.
class CoinPileCollectBuffer {
  CoinPileCollectBuffer(List<double> values)
    : values = Float64List.fromList(values);
  CoinPileCollectBuffer.count(double n) : values = Float64List(n.toInt());
  Float64List values;

  double operator [](double i) => values[i.toInt()];
  void operator []=(double i, double v) => values[i.toInt()] = v;

  double get length => values.length.toDouble();
  set length(double n) {
    if (n.toInt() <= values.length) return;
    values = Float64List(n.toInt())..setAll(0, values);
  }
}
