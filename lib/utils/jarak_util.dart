import 'dart:math' as math;

/// Titik koordinat (derajat).
class Koordinat {
  final double lat;
  final double lng;
  const Koordinat(this.lat, this.lng);

  @override
  String toString() => '$lat, $lng';
}

/// Jarak garis lurus (km) dengan rumus haversine.
double haversineKm(Koordinat a, Koordinat b) {
  const r = 6371.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.lat - a.lat);
  final dLng = rad(b.lng - a.lng);
  final h = math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.lat)) *
          math.cos(rad(b.lat)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(h));
}

/// Membaca koordinat hasil salinan Google Maps, contoh "-6.2655, 106.9918".
/// Mengembalikan null bila format salah atau di luar rentang.
Koordinat? parseKoordinat(String teks) {
  final bagian = teks
      .replaceAll(';', ',')
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  if (bagian.length != 2) return null;
  final lat = double.tryParse(bagian[0]);
  final lng = double.tryParse(bagian[1]);
  if (lat == null || lng == null) return null;
  if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
  return Koordinat(lat, lng);
}

/// Merapikan alamat supaya lebih mudah dikenali mesin pencari peta:
/// membuang patokan dalam kurung, RT/RW, nomor kios, dan awalan Kec./Kel.
String bersihkanAlamat(String alamat) {
  var a = alamat;
  a = a.replaceAll(RegExp(r'\([^)]*\)'), ' ');
  a = a.replaceAll(
      RegExp(r'\bRT\.?\s*\d+\s*/\s*RW\.?\s*\d+', caseSensitive: false), ' ');
  a = a.replaceAll(RegExp(r'\b(RT|RW)\.?\s*\d+', caseSensitive: false), ' ');
  a = a.replaceAll(RegExp(r'\bKios\s+\S+', caseSensitive: false), ' ');
  a = a.replaceAll(RegExp(r'\b(Kec|Kel|Kab)\.\s*', caseSensitive: false), ' ');
  a = a.replaceAll(RegExp(r'\bNo\.?\s*(?=\d)', caseSensitive: false), ' ');
  a = a.replaceAll(RegExp(r'\s+'), ' ');
  a = a.replaceAll(RegExp(r'\s+,'), ',');
  a = a.replaceAll(RegExp(r',(\s*,)+'), ',');
  return a.trim();
}

/// Daftar pertanyaan pencarian dari yang paling rinci ke yang paling umum.
/// Dicoba berurutan sampai ada hasil. Indeks 0 = alamat lengkap (akurat),
/// indeks berikutnya = perkiraan sampai tingkat kelurahan atau gedung.
List<String> kandidatQueryAlamat(String alamat) {
  final bersih = bersihkanAlamat(alamat);
  final bagian = bersih
      .split(',')
      .map((e) => e.replaceAll(RegExp(r'\b\d{5}\b'), '').trim())
      .where((e) => e.isNotEmpty)
      .toList();

  final out = <String>[];
  void tambah(String q) {
    final x = q.trim();
    if (x.isNotEmpty && !out.contains(x)) out.add(x);
  }

  tambah(bagian.join(', '));

  // Nama gedung/apartemen + dua bagian terakhir (kecamatan/kota).
  final gedung = bagian.where(
      (e) => RegExp(r'apartemen|apartment|mall|plaza|tower', caseSensitive: false)
          .hasMatch(e));
  if (gedung.isNotEmpty && bagian.length >= 2) {
    final akhir = bagian.sublist(bagian.length >= 3 ? bagian.length - 2 : 0);
    tambah('${gedung.first}, ${akhir.join(', ')}');
  }

  // Tanpa nama jalan: kelurahan, kecamatan, kota.
  if (bagian.length > 2) {
    tambah(bagian.sublist(1).join(', '));
  }
  return out.take(3).toList();
}

bool _adaJalan(String q) =>
    RegExp(r'\b(jl|jalan|gg|gang)\b', caseSensitive: false).hasMatch(q);

/// Merapikan teks ketikan kasir untuk pencarian saran alamat:
/// "jl pulosirih timur 3 blok ca no 42" menjadi "jalan pulosirih timur 3".
/// Nomor rumah, RT/RW, dan blok dibuang karena jarang ada di peta.
String normalisasiQuerySaran(String q) {
  var a = q.toLowerCase();
  a = a.replaceAll(RegExp(r'\bjl\.?\s*'), 'jalan ');
  a = a.replaceAll(RegExp(r'\bgg\.?\s*'), 'gang ');
  if (_adaJalan(a)) {
    a = a.replaceAll(RegExp(r'\bblok\s*\w+'), ' ');
  }
  a = a.replaceAll(RegExp(r'\bno\.?\s*\d+\w*'), ' ');
  a = a.replaceAll(RegExp(r'\b(rt|rw)\.?\s*\d+'), ' ');
  return a.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Membuang angka atau angka romawi di akhir nama jalan
/// ("jalan pulosirih timur 3" menjadi "jalan pulosirih timur").
String queryTanpaAngkaAkhir(String q) =>
    q.replaceAll(RegExp(r'(\s+(\d+|[ivx]+))+$'), '').trim();

/// Mengambil bagian detail dari ketikan kasir (blok, nomor, RT/RW)
/// supaya tidak hilang saat kasir memilih saran alamat.
String ekstrakDetailAlamat(String q) {
  final out = <String>[];
  final pola = [
    if (_adaJalan(q)) RegExp(r'\bblok\s*\w+', caseSensitive: false),
    RegExp(r'\bno\.?\s*\d+\w*', caseSensitive: false),
    RegExp(r'\b(rt|rw)\.?\s*\d+', caseSensitive: false),
  ];
  for (final r in pola) {
    for (final m in r.allMatches(q)) {
      out.add(m.group(0)!.trim());
    }
  }
  return out.join(' ');
}
