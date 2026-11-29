import 'package:flutter_test/flutter_test.dart';
import 'package:kasir_laundry/data/seed_data.dart';
import 'package:kasir_laundry/utils/jarak_util.dart';

void main() {
  const pekayon =
      'Jl. Kemandoran No.42, RT.004/RW.023, Pekayon Jaya, Kec. Bekasi Selatan, '
      'Kota Bekasi, Jawa Barat 17148 (Patokan: Dekat Zapay Jasa STNK)';
  const kelapaGading =
      'Grand Emerald Apartment, Kios GV10–11, Jl. Pegangsaan Dua No.3, '
      'Pegangsaan Dua, Kec. Kelapa Gading, Jakarta Utara';

  test('Jarak garis lurus Monas ke Bundaran HI sekitar 2 km', () {
    const monas = Koordinat(-6.1754, 106.8272);
    const bundaranHi = Koordinat(-6.1951, 106.8231);
    final km = haversineKm(monas, bundaranHi);
    expect(km, greaterThan(2.0));
    expect(km, lessThan(2.6));
  });

  test('Koordinat dari Google Maps dibaca dengan benar', () {
    final k = parseKoordinat('-6.2655, 106.9918');
    expect(k, isNotNull);
    expect(k!.lat, -6.2655);
    expect(k.lng, 106.9918);
    expect(parseKoordinat('abc'), isNull);
    expect(parseKoordinat('100, 200'), isNull);
    expect(parseKoordinat('-6.2'), isNull);
  });

  test('Alamat dibersihkan dari RT/RW, patokan, dan awalan Kec.', () {
    final b = bersihkanAlamat(pekayon);
    expect(b.contains('RT.'), isFalse);
    expect(b.contains('Patokan'), isFalse);
    expect(b.contains('Kec.'), isFalse);
    expect(b.contains('Pekayon Jaya'), isTrue);
  });

  test('Kandidat pencarian dari rinci ke umum', () {
    final k = kandidatQueryAlamat(pekayon);
    expect(k.first,
        'Jl. Kemandoran 42, Pekayon Jaya, Bekasi Selatan, Kota Bekasi, Jawa Barat');
    expect(k.last,
        'Pekayon Jaya, Bekasi Selatan, Kota Bekasi, Jawa Barat');

    final g = kandidatQueryAlamat(kelapaGading);
    expect(g[1], 'Grand Emerald Apartment, Kelapa Gading, Jakarta Utara');
  });

  test('Ketikan kasir dirapikan untuk saran alamat', () {
    const q = 'jl pulosirih timur 3 blok ca no 42';
    expect(normalisasiQuerySaran(q), 'jalan pulosirih timur 3');
    expect(queryTanpaAngkaAkhir(normalisasiQuerySaran(q)),
        'jalan pulosirih timur');
    expect(ekstrakDetailAlamat(q), 'blok ca no 42');
    expect(normalisasiQuerySaran('gg. keluarga no 5'), 'gang keluarga');
    // nama tempat seperti "Blok M" tidak boleh ikut terhapus
    expect(normalisasiQuerySaran('Blok M Square'), 'blok m square');
  });

  test('Ada enam cabang resmi dengan kode berbeda', () {
    final c = cabangResmi();
    expect(c.length, 6);
    expect(c.map((e) => e.kode).toSet().length, 6);
    expect(c.map((e) => e.kode),
        containsAll(['PKY', 'CPT', 'KGD', 'KMG', 'PPV', 'CKR']));
    expect(c.every((e) => e.alamat.isNotEmpty), isTrue);
  });
}
