import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../data/app_store.dart';
import '../models/models.dart';
import '../utils/jarak_util.dart';

enum StatusJarak { tepat, perkiraan, gagal }

class HasilJarak {
  final StatusJarak status;
  final double? km;
  final String pesan;
  const HasilJarak(this.status, this.km, this.pesan);
}

/// Satu baris saran alamat (seperti daftar lokasi saat memesan ojek online).
class SaranAlamat {
  final String judul;
  final String subjudul;
  final Koordinat titik;
  const SaranAlamat(this.judul, this.subjudul, this.titik);

  String get label => subjudul.isEmpty ? judul : '$judul, $subjudul';
}

/// Saran alamat dan jarak jalan dari cabang ke alamat pelanggan.
///
/// Memakai layanan publik gratis berbasis OpenStreetMap:
/// - Photon: saran alamat saat mengetik (boleh untuk autocomplete)
/// - Nominatim: mengubah alamat lengkap menjadi koordinat (tanpa autocomplete,
///   maksimal 1 permintaan per detik)
/// - OSRM: jarak rute jalan
/// Semuanya tanpa jaminan layanan, jadi cocok untuk tugas dan pemakaian ringan.
/// Untuk toko sungguhan, ganti dengan layanan berbayar (Google Maps, dll.)
/// di berkas ini saja.
class JarakService {
  JarakService._();
  static final JarakService instance = JarakService._();

  static const _ua = 'SendShoesCareKasir/1.0 (tugas kuliah Mobile Programming)';
  static const _jedaMs = 1100; // Nominatim dan OSRM
  static const _jedaSaranMs = 350; // Photon
  static const _batasWaktu = Duration(seconds: 12);

  /// Area pencarian saran (minLon,minLat,maxLon,maxLat): Jabodetabek.
  static const _areaSaran = '106.4,-6.7,107.5,-5.8';

  DateTime _terakhir = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _terakhirSaran = DateTime.fromMillisecondsSinceEpoch(0);
  Future<void> _antrian = Future.value();
  final Map<String, (Koordinat, bool)> _cacheAlamat = {};
  final Map<String, List<SaranAlamat>> _cacheSaran = {};

  Map<String, String> get _header =>
      kIsWeb ? const <String, String>{} : const {'User-Agent': _ua};

  Future<T> _serial<T>(Future<T> Function() kerja) {
    final hasil = _antrian.then((_) => kerja());
    _antrian = hasil.then((_) {}, onError: (_) {});
    return hasil;
  }

  Future<void> _jeda() async {
    final selisih = DateTime.now().difference(_terakhir).inMilliseconds;
    if (selisih < _jedaMs) {
      await Future<void>.delayed(Duration(milliseconds: _jedaMs - selisih));
    }
    _terakhir = DateTime.now();
  }

  // --------------------------------------------------------- saran alamat
  /// Saran lokasi untuk ketikan kasir. Melempar exception bila gagal jaringan.
  Future<List<SaranAlamat>> cariSaran(String ketikan, {Koordinat? bias}) async {
    final kunci = ketikan.trim().toLowerCase();
    final cache = _cacheSaran[kunci];
    if (cache != null) return cache;

    final utama = normalisasiQuerySaran(ketikan);
    final kandidat = <String>[];
    for (final q in [utama, queryTanpaAngkaAkhir(utama)]) {
      if (q.length >= 3 && !kandidat.contains(q)) kandidat.add(q);
    }
    for (final q in kandidat) {
      final hasil = await _photon(q, bias);
      if (hasil.isNotEmpty) {
        _cacheSaran[kunci] = hasil;
        return hasil;
      }
    }
    return [];
  }

  Future<List<SaranAlamat>> _photon(String q, Koordinat? bias) async {
    final selisih = DateTime.now().difference(_terakhirSaran).inMilliseconds;
    if (selisih < _jedaSaranMs) {
      await Future<void>.delayed(Duration(milliseconds: _jedaSaranMs - selisih));
    }
    _terakhirSaran = DateTime.now();

    final b = bias ?? const Koordinat(-6.25, 106.9);
    final uri = Uri.https('photon.komoot.io', '/api/', {
      'q': q,
      'limit': '6',
      'lat': '${b.lat}',
      'lon': '${b.lng}',
      'bbox': _areaSaran,
    });
    final res = await http.get(uri, headers: _header).timeout(_batasWaktu);
    if (res.statusCode != 200) {
      throw Exception('Saran alamat gagal (kode ${res.statusCode})');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final fitur = data['features'] as List? ?? [];

    final out = <SaranAlamat>[];
    final terlihat = <String>{};
    for (final f in fitur) {
      final m = f as Map<String, dynamic>;
      final p = (m['properties'] as Map<String, dynamic>?) ?? {};
      final koord = (m['geometry'] as Map<String, dynamic>?)?['coordinates'];
      if (koord is! List || koord.length < 2) continue;
      final titik =
          Koordinat((koord[1] as num).toDouble(), (koord[0] as num).toDouble());

      String? ambil(String k) {
        final v = p[k];
        return (v is String && v.trim().isNotEmpty) ? v.trim() : null;
      }

      final nama = ambil('name');
      final jalan = ambil('street');
      final no = ambil('housenumber');
      final jalanLengkap = jalan == null ? null : (no == null ? jalan : '$jalan $no');

      final judul = nama ??
          jalanLengkap ??
          ambil('district') ??
          ambil('locality') ??
          ambil('city') ??
          'Lokasi';
      final bagian = <String>[
        if (nama != null && jalanLengkap != null) jalanLengkap,
        ?ambil('locality'),
        ?ambil('district'),
        ?ambil('city'),
        ?ambil('county'),
        ?ambil('state'),
      ];
      final sub = <String>[];
      for (final b2 in bagian) {
        if (b2 != judul && !sub.contains(b2)) sub.add(b2);
      }
      final s = SaranAlamat(judul, sub.take(4).join(', '), titik);
      if (terlihat.add(s.label.toLowerCase())) out.add(s);
      if (out.length >= 5) break;
    }
    return out;
  }

  // ----------------------------------------------------------- geocoding
  /// Hasil: (koordinat, perkiraan). perkiraan = true bila hanya ketemu
  /// sampai tingkat kelurahan/gedung, bukan alamat persis.
  Future<(Koordinat, bool)?> _geocode(String alamat) async {
    final kunci = alamat.trim().toLowerCase();
    final cache = _cacheAlamat[kunci];
    if (cache != null) return cache;

    final kandidat = kandidatQueryAlamat(alamat);
    for (var i = 0; i < kandidat.length; i++) {
      await _jeda();
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': kandidat[i],
        'format': 'jsonv2',
        'limit': '1',
        'countrycodes': 'id',
        'accept-language': 'id',
      });
      final res = await http.get(uri, headers: _header).timeout(_batasWaktu);
      if (res.statusCode != 200) {
        throw Exception('Pencarian alamat gagal (kode ${res.statusCode})');
      }
      final data = jsonDecode(res.body) as List;
      if (data.isNotEmpty) {
        final m = data.first as Map<String, dynamic>;
        final k = Koordinat(
            double.parse(m['lat'].toString()), double.parse(m['lon'].toString()));
        final hasil = (k, i > 0);
        _cacheAlamat[kunci] = hasil;
        return hasil;
      }
    }
    return null;
  }

  // ------------------------------------------------------------- rute
  /// Jarak rute mobil/motor dalam km, atau null bila layanan rute gagal.
  Future<double?> _jarakJalan(Koordinat a, Koordinat b) async {
    await _jeda();
    final uri = Uri.https(
      'router.project-osrm.org',
      '/route/v1/driving/${a.lng},${a.lat};${b.lng},${b.lat}',
      {'overview': 'false'},
    );
    final res = await http.get(uri, headers: _header).timeout(_batasWaktu);
    if (res.statusCode != 200) return null;
    final m = jsonDecode(res.body) as Map<String, dynamic>;
    if (m['code'] != 'Ok') return null;
    final routes = m['routes'] as List;
    if (routes.isEmpty) return null;
    final meter = (routes.first as Map<String, dynamic>)['distance'];
    return (meter as num).toDouble() / 1000;
  }

  /// Titik cabang: koordinat tersimpan, atau dicari dari alamat cabang.
  Future<({Koordinat? titik, bool perkiraan, HasilJarak? gagal})> _asal(
      Cabang cabang) async {
    if (cabang.lat != null && cabang.lng != null) {
      return (
        titik: Koordinat(cabang.lat!, cabang.lng!),
        perkiraan: false,
        gagal: null
      );
    }
    if (cabang.alamat.trim().isEmpty) {
      return (
        titik: null,
        perkiraan: false,
        gagal: const HasilJarak(StatusJarak.gagal, null,
            'Alamat cabang belum diisi. Isi di Kelola > Cabang.')
      );
    }
    final g = await _geocode(cabang.alamat);
    if (g == null) {
      return (
        titik: null,
        perkiraan: false,
        gagal: const HasilJarak(
            StatusJarak.gagal,
            null,
            'Lokasi cabang tidak ditemukan. Isi koordinat cabang di '
            'Kelola > Cabang, atau isi jarak manual.')
      );
    }
    // Simpan hanya bila lokasinya tepat, supaya tidak mengunci titik kasar.
    if (!g.$2) {
      AppStore.instance.simpanKoordinatCabang(cabang.id, g.$1.lat, g.$1.lng);
    }
    return (titik: g.$1, perkiraan: g.$2, gagal: null);
  }

  HasilJarak _hasil(Cabang cabang, Koordinat asal, Koordinat tujuan,
      double? jalan, bool perkiraan) {
    final garisLurus = jalan == null;
    final mentah = jalan ?? haversineKm(asal, tujuan) * 1.3;
    final km = (mentah * 10).round() / 10;
    final teks = km.toStringAsFixed(1).replaceAll('.', ',');
    if (!perkiraan && !garisLurus) {
      return HasilJarak(StatusJarak.tepat, km,
          'Jarak rute sekitar $teks km dari cabang ${cabang.nama}.');
    }
    final sebab = garisLurus
        ? 'layanan rute tidak tersedia, dihitung dari garis lurus'
        : 'alamat hanya ditemukan sampai tingkat kelurahan';
    return HasilJarak(StatusJarak.perkiraan, km,
        'Jarak perkiraan sekitar $teks km ($sebab). Cek di Google Maps bila perlu.');
  }

  HasilJarak _galat(Object e) {
    if (e is TimeoutException) {
      return const HasilJarak(StatusJarak.gagal, null,
          'Server peta tidak merespons. Coba lagi atau isi jarak manual.');
    }
    return HasilJarak(StatusJarak.gagal, null,
        'Tidak bisa menghitung otomatis (periksa koneksi internet). '
        'Isi jarak manual. (${e.runtimeType})');
  }

  /// Jarak ke titik yang sudah dipilih dari daftar saran (tanpa geocoding).
  Future<HasilJarak> hitungKeTitik({
    required Cabang cabang,
    required Koordinat tujuan,
  }) =>
      _serial(() async {
        try {
          final a = await _asal(cabang);
          if (a.gagal != null) return a.gagal!;
          final jalan = await _jarakJalan(a.titik!, tujuan);
          return _hasil(cabang, a.titik!, tujuan, jalan, a.perkiraan);
        } catch (e) {
          return _galat(e);
        }
      });

  /// Jarak ke alamat yang diketik bebas (dicari koordinatnya dulu).
  Future<HasilJarak> hitung({
    required Cabang cabang,
    required String alamatPelanggan,
  }) =>
      _serial(() async {
        try {
          final a = await _asal(cabang);
          if (a.gagal != null) return a.gagal!;
          final t = await _geocode(alamatPelanggan);
          if (t == null) {
            return const HasilJarak(
                StatusJarak.gagal,
                null,
                'Alamat pelanggan tidak ditemukan. Pilih dari saran alamat, '
                'atau tambahkan nama jalan, kelurahan, atau kota, atau isi jarak manual.');
          }
          final jalan = await _jarakJalan(a.titik!, t.$1);
          return _hasil(cabang, a.titik!, t.$1, jalan, a.perkiraan || t.$2);
        } catch (e) {
          return _galat(e);
        }
      });
}
