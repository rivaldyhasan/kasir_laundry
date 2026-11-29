import 'package:flutter/material.dart';

import 'format.dart';
import 'tema.dart';

// =============================================================================
// Tarif antar-jemput Send Shoes Care (harga PP: jemput + antar sekali bayar).
//
// Ubah angka di bagian PENGATURAN di bawah ini; tabel tarif di aplikasi,
// hitungan otomatis, dan saran ke kasir ikut berubah.
// =============================================================================

// ------------------------------- PENGATURAN ---------------------------------

/// Promo antar-jemput berlaku bila jumlah pasang minimal sekian...
const int kMinPasangPromo = 3;

/// ...DAN total biaya layanan sepatu minimal sekian. Syarat ini menjaga
/// margin: tiga sepatu murah (mis. Kids Shoes) tidak ikut promo.
const int kMinSubtotalPromo = 150000;

class _Tier {
  final double sampaiKm; // batas atas jarak (inklusif)
  final int biaya; // 0 = gratis
  const _Tier(this.sampaiKm, this.biaya);
}

/// Tarif promo (>= kMinPasangPromo pasang dan >= kMinSubtotalPromo).
const List<_Tier> _tierPromo = [
  _Tier(5, 0), // 0-5 km GRATIS
  _Tier(8, 20000), // 5-8 km
];

/// Tarif reguler (1-2 pasang, atau belum memenuhi syarat promo).
const List<_Tier> _tierReguler = [
  _Tier(3, 20000), // 0-3 km
  _Tier(5, 25000), // 3-5 km
  _Tier(8, 35000), // 5-8 km
];

// ------------------------------ PERHITUNGAN ---------------------------------

enum JenisTarif { gratis, berbayar, custom }

class HasilTarif {
  final JenisTarif jenis;
  final int biaya; // 0 untuk gratis dan custom (custom diisi manual)
  final String kelompok; // contoh: "Promo | 0-5 km"
  final bool promo;
  const HasilTarif(this.jenis, this.biaya, this.kelompok, {this.promo = false});
  bool get custom => jenis == JenisTarif.custom;
  bool get gratis => jenis == JenisTarif.gratis;
}

String _km(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

bool promoBerlaku(int jumlahPasang, int subtotalLayanan) =>
    jumlahPasang >= kMinPasangPromo && subtotalLayanan >= kMinSubtotalPromo;

/// Batas atas jarak bersifat inklusif: 5 km masuk tier 0-5 km.
/// Di atas tier terakhir, biaya Custom (diisi kasir sesuai kesepakatan).
HasilTarif hitungTarifAntarJemput({
  required int jumlahPasang,
  required double jarakKm,
  required int subtotalLayanan,
}) {
  final km = jarakKm < 0 ? 0.0 : jarakKm;
  final promo = promoBerlaku(jumlahPasang, subtotalLayanan);
  final tiers = promo ? _tierPromo : _tierReguler;
  final nama = promo ? 'Promo' : 'Reguler';

  var bawah = 0.0;
  for (final t in tiers) {
    if (km <= t.sampaiKm) {
      return HasilTarif(
        t.biaya == 0 ? JenisTarif.gratis : JenisTarif.berbayar,
        t.biaya,
        '$nama | ${_km(bawah)}-${_km(t.sampaiKm)} km',
        promo: promo,
      );
    }
    bawah = t.sampaiKm;
  }
  return HasilTarif(
    JenisTarif.custom,
    0,
    '$nama | di atas ${_km(bawah)} km',
    promo: promo,
  );
}

/// Saran untuk kasir agar pelanggan mencapai promo antar-jemput.
/// Mengembalikan null bila tidak ada saran.
String? saranAntarJemput({
  required int jumlahPasang,
  required double jarakKm,
  required int subtotalLayanan,
}) {
  if (jumlahPasang < 1 || promoBerlaku(jumlahPasang, subtotalLayanan)) {
    return null;
  }
  final sekarang = hitungTarifAntarJemput(
      jumlahPasang: jumlahPasang,
      jarakKm: jarakKm,
      subtotalLayanan: subtotalLayanan);

  // Perkiraan setelah menambah pasang sampai syarat jumlah terpenuhi.
  final kurangPasang =
      jumlahPasang >= kMinPasangPromo ? 0 : kMinPasangPromo - jumlahPasang;
  final rataPerPasang = subtotalLayanan ~/ jumlahPasang;
  final perkiraan = subtotalLayanan + kurangPasang * rataPerPasang;
  final kurangNominal = kMinSubtotalPromo - perkiraan;

  final promo = hitungTarifAntarJemput(
      jumlahPasang: kMinPasangPromo,
      jarakKm: jarakKm,
      subtotalLayanan: kMinSubtotalPromo);
  if (promo.custom) return null;
  if (!sekarang.custom && promo.biaya >= sekarang.biaya) return null;

  final hasil = promo.gratis ? 'GRATIS' : rupiah(promo.biaya);
  final hemat = (!sekarang.custom && promo.biaya < sekarang.biaya)
      ? ' (hemat ${rupiah(sekarang.biaya - promo.biaya)})'
      : '';

  if (kurangPasang > 0 && kurangNominal <= 0) {
    return 'Tambah $kurangPasang pasang lagi, antar-jemput jadi $hasil$hemat.';
  }
  if (kurangPasang > 0) {
    return 'Tambah $kurangPasang pasang lagi dengan total layanan minimal '
        '${rupiah(kMinSubtotalPromo)}, antar-jemput jadi $hasil$hemat.';
  }
  return 'Total layanan kurang ${rupiah(kMinSubtotalPromo - subtotalLayanan)} '
      'lagi untuk promo antar-jemput: $hasil$hemat.';
}

// ------------------------------- TAMPILAN -----------------------------------

/// Teks biaya untuk tampilan: 0 ditulis GRATIS.
String labelBiayaAntarJemput(int biaya) => biaya == 0 ? 'GRATIS' : rupiah(biaya);

/// Tampilkan jarak tanpa angka nol di belakang koma (4.0 menjadi 4).
String labelJarakKm(double km) =>
    km == km.roundToDouble() ? '${km.round()} km' : '${km.toStringAsFixed(1)} km';

/// Dialog berisi tabel tarif lengkap (dibuat dari pengaturan di atas).
Future<void> tampilkanTabelTarif(BuildContext context) {
  Widget baris(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(a)),
            Text(b, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      );

  List<Widget> daftar(List<_Tier> tiers) {
    final out = <Widget>[];
    var bawah = 0.0;
    for (final t in tiers) {
      out.add(baris('${_km(bawah)}-${_km(t.sampaiKm)} km',
          t.biaya == 0 ? 'GRATIS' : rupiah(t.biaya)));
      bawah = t.sampaiKm;
    }
    out.add(baris('di atas ${_km(bawah)} km', 'Custom'));
    return out;
  }

  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Tarif antar-jemput'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Harga PP (jemput + antar).',
                style: TextStyle(color: Colors.grey, fontSize: 12)),
            const SizedBox(height: 10),
            LabelKecil(
                'Promo: $kMinPasangPromo pasang atau lebih, total min ${rupiah(kMinSubtotalPromo)}'),
            const SizedBox(height: 4),
            ...daftar(_tierPromo),
            const SizedBox(height: 10),
            const LabelKecil('Reguler'),
            const SizedBox(height: 4),
            ...daftar(_tierReguler),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Tutup')),
      ],
    ),
  );
}
