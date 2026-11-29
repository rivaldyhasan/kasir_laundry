import 'package:flutter_test/flutter_test.dart';
import 'package:kasir_laundry/utils/tarif_antar_jemput.dart';

void main() {
  HasilTarif t(int pasang, double km, int subtotal) => hitungTarifAntarJemput(
      jumlahPasang: pasang, jarakKm: km, subtotalLayanan: subtotal);

  test('Customer A: 3 pasang, 4 km, total 150 ribu = GRATIS', () {
    expect(t(3, 4, 150000).gratis, isTrue);
  });

  test('Customer B: 2 pasang, 4 km = Rp25.000 (reguler)', () {
    expect(t(2, 4, 100000).biaya, 25000);
  });

  test('Customer C: 5 pasang, 7 km, total 300 ribu = Rp20.000 (promo)', () {
    expect(t(5, 7, 300000).biaya, 20000);
  });

  test('Customer D: 1 pasang, 10 km = custom', () {
    expect(t(1, 10, 60000).custom, isTrue);
  });

  test('3 pasang murah (total di bawah syarat) tidak dapat promo', () {
    final h = t(3, 4, 75000);
    expect(h.gratis, isFalse);
    expect(h.promo, isFalse);
    expect(h.biaya, 25000);
  });

  test('Batas jarak promo bersifat inklusif di batas atas', () {
    expect(t(3, 5, 150000).gratis, isTrue);
    expect(t(3, 5.1, 150000).biaya, 20000);
    expect(t(3, 8, 150000).biaya, 20000);
    expect(t(3, 8.1, 150000).custom, isTrue);
  });

  test('Batas jarak reguler', () {
    expect(t(2, 3, 100000).biaya, 20000);
    expect(t(2, 3.1, 100000).biaya, 25000);
    expect(t(2, 5, 100000).biaya, 25000);
    expect(t(2, 5.1, 100000).biaya, 35000);
    expect(t(2, 8, 100000).biaya, 35000);
    expect(t(2, 8.1, 100000).custom, isTrue);
  });

  test('Saran antar-jemput', () {
    // 2 pasang, 4 km: tambah 1 pasang jadi GRATIS
    final a = saranAntarJemput(
        jumlahPasang: 2, jarakKm: 4, subtotalLayanan: 100000);
    expect(a, isNotNull);
    expect(a!.contains('GRATIS'), isTrue);
    // 3 pasang tapi total kurang dari syarat: sarankan tambah layanan
    final b = saranAntarJemput(
        jumlahPasang: 3, jarakKm: 4, subtotalLayanan: 75000);
    expect(b, isNotNull);
    expect(b!.contains('kurang'), isTrue);
    // sudah dapat promo: tidak ada saran
    expect(
        saranAntarJemput(jumlahPasang: 3, jarakKm: 4, subtotalLayanan: 150000),
        isNull);
    // terlalu jauh: tidak ada saran
    expect(
        saranAntarJemput(jumlahPasang: 1, jarakKm: 15, subtotalLayanan: 50000),
        isNull);
  });
}
