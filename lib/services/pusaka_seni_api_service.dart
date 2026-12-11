import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import '../models/scoring_models.dart';

enum GelanggangVerificationStatus {
  valid,
  emptyCode,
  notFound,
  noEventLinked,
  networkError,
}

class GelanggangVerificationResult {
  final GelanggangVerificationStatus status;
  final VerifiedGelanggangInfo? info;
  final String message;

  const GelanggangVerificationResult({
    required this.status,
    this.info,
    required this.message,
  });

  bool get isValid =>
      status == GelanggangVerificationStatus.valid && info != null;
}

class PusakaSeniApiService {
  static const String baseUrl = 'https://beseni-temp.pusakarinjani.my.id';
  static const String baseApiUrl = '$baseUrl/api';
  static const String staticToken =
      'd184ac1ac83b201cafd536675c01356ea36bcbd608ca30a66f62a617887d2561fc8017dd07e98c30cc591690e626a271c3402dbf3d73529e72368522fa1159fbe249d8810975cee031bec033355e6fa258a713b5c1df4d89d02e08454f60ddd33de09f765579aee70784ed6b9aa54e866a1b642304306510dd7e470d93201447';
  static const Duration _timeout = Duration(seconds: 8);

  static final http.Client _sharedClient = http.Client();
  http.Client get _client => _sharedClient;

  /// Last server wall-clock timestamp parsed from HTTP `Date` response header.
  /// Used to eliminate cross-device clock skew when syncing live timers.
  DateTime? lastServerTime;
  int? lastRequestMidpointMs;
  int? lastRequestRttMs;

  /// Millisecond-precision server timestamp parsed from Strapi JSON `updatedAt`
  /// on write responses, paired with the local UTC midpoint of that request.
  int? lastExactServerTimeMs;
  int? lastExactServerMidpointMs;

  static DateTime? _parseHttpDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    // RFC 1123: "Thu, 26 Nov 2026 14:40:12 GMT"
    final match = RegExp(
      r'^[A-Za-z]{3},\s+(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s+(\d{2}):(\d{2}):(\d{2})\s+GMT$',
    ).firstMatch(raw.trim());
    if (match == null) return DateTime.tryParse(raw.trim())?.toUtc();
    const months = {
      'Jan': 1,
      'Feb': 2,
      'Mar': 3,
      'Apr': 4,
      'May': 5,
      'Jun': 6,
      'Jul': 7,
      'Aug': 8,
      'Sep': 9,
      'Oct': 10,
      'Nov': 11,
      'Dec': 12,
    };
    final month = months[match.group(2)];
    if (month == null) return null;
    return DateTime.utc(
      int.parse(match.group(3)!),
      month,
      int.parse(match.group(1)!),
      int.parse(match.group(4)!),
      int.parse(match.group(5)!),
      int.parse(match.group(6)!),
    );
  }

  // Singleton instance
  static final PusakaSeniApiService _instance =
      PusakaSeniApiService._internal();
  factory PusakaSeniApiService() => _instance;
  PusakaSeniApiService._internal();

  Map<String, String> _headers({bool isJson = false}) {
    final headers = <String, String>{
      'Authorization': 'Bearer $staticToken',
      'Accept': 'application/json',
    };
    if (isJson) {
      headers['Content-Type'] = 'application/json';
    }
    // Browsers manage User-Agent automatically and reject manual overrides.
    if (!kIsWeb) {
      headers['User-Agent'] =
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36';
    }
    return headers;
  }

  Future<dynamic> _get(String endpoint) async {
    final uri = Uri.parse('$baseApiUrl$endpoint');
    final int t0 = DateTime.now().toUtc().millisecondsSinceEpoch;
    final response = await _client
        .get(uri, headers: _headers())
        .timeout(_timeout);
    final int t1 = DateTime.now().toUtc().millisecondsSinceEpoch;
    lastRequestMidpointMs = (t0 + t1) ~/ 2;
    lastRequestRttMs = t1 - t0;
    final serverDate = _parseHttpDate(response.headers['date']);
    if (serverDate != null) {
      lastServerTime = serverDate;
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return jsonDecode(response.body);
    }
    throw Exception(
      'Request failed: ${response.statusCode} - ${response.body}',
    );
  }

  /// Extracts athletes scheduled in a specific Gelanggang from Strapi `/jadwals`
  /// records, enforcing [lockedEventId] / [lockedEventDocId] when present so
  /// athletes from other events or gelanggangs never leak into this arena.
  static List<AthleteModel> extractAthletesFromJadwals(
    List<dynamic> jadwals, {
    String? lockedEventId,
    String? lockedEventDocId,
    String? lockedGelanggangDocId,
  }) {
    final List<AthleteModel> results = [];
    final Set<String> seenKeys = {};

    for (final rawJadwal in jadwals) {
      if (rawJadwal is! Map) continue;
      final jadwal = Map<String, dynamic>.from(rawJadwal);

      // Enforce locked event if the jadwal carries an event relation
      final jadwalEvent = jadwal['event'] is Map
          ? jadwal['event'] as Map
          : null;
      if (jadwalEvent != null) {
        final jEvDoc = jadwalEvent['documentId']?.toString() ?? '';
        final jEvId = jadwalEvent['id']?.toString() ?? '';
        if (lockedEventDocId != null &&
            lockedEventDocId.isNotEmpty &&
            jEvDoc.isNotEmpty &&
            jEvDoc != lockedEventDocId) {
          continue;
        }
        if (lockedEventId != null &&
            lockedEventId.isNotEmpty &&
            jEvId.isNotEmpty &&
            jEvId != lockedEventId) {
          continue;
        }
      }

      // Enforce locked gelanggang if the jadwal carries a gelanggang relation
      final jadwalGel = jadwal['gelanggang'] is Map
          ? jadwal['gelanggang'] as Map
          : null;
      if (jadwalGel != null &&
          lockedGelanggangDocId != null &&
          lockedGelanggangDocId.isNotEmpty) {
        final jGelDoc = jadwalGel['documentId']?.toString() ?? '';
        if (jGelDoc.isNotEmpty && jGelDoc != lockedGelanggangDocId) {
          continue;
        }
      }

      final poolMap = jadwal['pool'] is Map ? jadwal['pool'] as Map : null;
      if (poolMap == null) continue;

      final poolName =
          poolMap['pool_name']?.toString() ??
          poolMap['nama_pool']?.toString() ??
          'Pool A';
      final poolDocId = poolMap['documentId']?.toString();
      final poolCategory = poolMap['kategori']?.toString();
      final nomorPartai = jadwal['nomor_partai']?.toString().trim();
      final pesertas = poolMap['pesertas'];
      if (pesertas is! List) continue;

      for (final rawPeserta in pesertas) {
        if (rawPeserta is! Map) continue;
        final pesertaMap = Map<String, dynamic>.from(rawPeserta);
        final docId =
            pesertaMap['documentId']?.toString() ??
            pesertaMap['id']?.toString() ??
            '';
        final dedupeKey = docId.isNotEmpty
            ? docId
            : '${pesertaMap['name']}_${nomorPartai ?? ''}';
        if (!seenKeys.add(dedupeKey)) continue;

        results.add(
          AthleteModel.fromJson(
            pesertaMap,
            overridePartai: (nomorPartai != null && nomorPartai.isNotEmpty)
                ? nomorPartai
                : null,
            overridePoolName: poolName,
            overridePoolDocId: poolDocId,
            overrideCategory: poolCategory,
            overrideEventId: lockedEventId ?? jadwalEvent?['id']?.toString(),
            overrideEventDocId:
                lockedEventDocId ?? jadwalEvent?['documentId']?.toString(),
            overrideGelanggangDocId:
                lockedGelanggangDocId ?? jadwalGel?['documentId']?.toString(),
          ),
        );
      }
    }
    return results;
  }

  /// Strictly verifies an arena code against Strapi `/gelanggangs`.
  /// Rejects arbitrary/unregistered codes, rejects gelanggangs not linked to
  /// an Event created by an Admin Event, and rejects when server verification
  /// cannot be reached.
  Future<GelanggangVerificationResult> verifyGelanggangStrict(
    String code,
  ) async {
    final clean = code.trim();
    if (clean.isEmpty) {
      return const GelanggangVerificationResult(
        status: GelanggangVerificationStatus.emptyCode,
        message: 'Masukkan kode gelanggang terlebih dahulu.',
      );
    }

    try {
      final encoded = Uri.encodeQueryComponent(clean);
      final response = await _get(
        '/gelanggangs?filters[arena_code][\$eqi]=$encoded&populate[event]=true&pagination[pageSize]=10',
      );
      if (response is Map && response['data'] is List) {
        final upper = clean.toUpperCase();
        VerifiedGelanggangInfo? unlinkedMatch;
        for (final raw in (response['data'] as List)) {
          if (raw is! Map) continue;
          final map = Map<String, dynamic>.from(raw);
          final ac = map['arena_code']?.toString().trim().toUpperCase() ?? '';
          if (ac != upper) continue;
          final info = VerifiedGelanggangInfo.fromJson(map);
          if (info.hasValidEvent) {
            return GelanggangVerificationResult(
              status: GelanggangVerificationStatus.valid,
              info: info,
              message: 'Kode gelanggang terverifikasi.',
            );
          }
          unlinkedMatch ??= info;
        }
        if (unlinkedMatch != null) {
          return GelanggangVerificationResult(
            status: GelanggangVerificationStatus.noEventLinked,
            message:
                'Kode gelanggang "$clean" belum terhubung ke Event aktif. Hubungi Admin Event.',
          );
        }
        return GelanggangVerificationResult(
          status: GelanggangVerificationStatus.notFound,
          message:
              'Kode gelanggang "$clean" tidak ditemukan. Pastikan kode sudah dibuat oleh Admin Event.',
        );
      }
      return const GelanggangVerificationResult(
        status: GelanggangVerificationStatus.networkError,
        message:
            'Respon server tidak valid saat memverifikasi kode gelanggang.',
      );
    } catch (_) {
      return const GelanggangVerificationResult(
        status: GelanggangVerificationStatus.networkError,
        message:
            'Gagal terhubung ke server untuk memverifikasi kode gelanggang. Periksa koneksi internet Anda.',
      );
    }
  }

  /// Verifies an arena code strictly against Strapi `/gelanggangs` and returns
  /// its linked Event metadata only if it exists and is linked to an Event.
  Future<VerifiedGelanggangInfo?> verifyGelanggangByCode(String code) async {
    final result = await verifyGelanggangStrict(code);
    return result.isValid ? result.info : null;
  }

  // Fetch Pesertas scoped to the locked Event ID & verified Gelanggang
  Future<List<AthleteModel>> fetchPesertas({
    String? eventId,
    String? eventDocId,
    String? gelanggangDocId,
    String? rawArenaCode,
    bool fallbackToSample = false,
  }) async {
    final bool hasGelanggangFilter =
        (gelanggangDocId != null && gelanggangDocId.isNotEmpty) ||
        (rawArenaCode != null && rawArenaCode.isNotEmpty);
    final bool hasEventFilter =
        (eventDocId != null && eventDocId.isNotEmpty) ||
        (eventId != null && eventId.isNotEmpty);

    try {
      // 1. Primary: Fetch athletes scheduled in this specific Gelanggang
      //    (and locked Event when present) via `/jadwals`.
      if (hasGelanggangFilter) {
        final String gelFilter =
            (gelanggangDocId != null && gelanggangDocId.isNotEmpty)
            ? 'filters[gelanggang][documentId][\$eq]=${Uri.encodeQueryComponent(gelanggangDocId)}'
            : 'filters[gelanggang][arena_code][\$eq]=${Uri.encodeQueryComponent(rawArenaCode!)}';
        final json = await _get(
          '/jadwals?$gelFilter&populate[pool][populate][pesertas]=true&populate[event]=true&populate[gelanggang]=true&sort=nomor_partai:asc&pagination[pageSize]=100',
        );
        if (json is Map && json['data'] is List) {
          final scheduled = extractAthletesFromJadwals(
            json['data'] as List,
            lockedEventId: eventId,
            lockedEventDocId: eventDocId,
            lockedGelanggangDocId: gelanggangDocId,
          );
          if (scheduled.isNotEmpty) {
            return scheduled;
          }
        }
      }

      // 2. Secondary: If locked to an Event ID (e.g. jadwal pools not assigned yet),
      //    fetch pesertas directly linked to that locked Event.
      if (hasEventFilter) {
        final String evFilter = (eventDocId != null && eventDocId.isNotEmpty)
            ? 'filters[event][documentId][\$eq]=${Uri.encodeQueryComponent(eventDocId)}'
            : 'filters[event][id][\$eq]=${Uri.encodeQueryComponent(eventId!)}';
        final json = await _get(
          '/pesertas?$evFilter&populate[pool]=true&populate[event]=true&pagination[pageSize]=100',
        );
        if (json is Map && json['data'] is List) {
          final list = (json['data'] as List)
              .whereType<Map>()
              .map(
                (item) => AthleteModel.fromJson(
                  Map<String, dynamic>.from(item),
                  overrideEventId: eventId,
                  overrideEventDocId: eventDocId,
                  overrideGelanggangDocId: gelanggangDocId,
                ),
              )
              .toList();
          if (list.isNotEmpty) {
            return list;
          }
        }
      }

      // 3. Unscoped fallback (only when no event/gelanggang lock is active)
      if (!hasGelanggangFilter && !hasEventFilter) {
        final json = await _get(
          '/pesertas?populate[pool]=true&populate[event]=true&pagination[pageSize]=100',
        );
        if (json is Map && json['data'] is List) {
          final list = (json['data'] as List)
              .whereType<Map>()
              .map(
                (item) =>
                    AthleteModel.fromJson(Map<String, dynamic>.from(item)),
              )
              .toList();
          if (list.isNotEmpty) {
            return list;
          }
        }
      }
    } catch (_) {
      // Graceful fallback to samples if offline
    }
    return fallbackToSample ? AthleteModel.getSampleAthletes() : [];
  }

  // Fetch Gelanggangs from live API (including linked event config)
  Future<List<Map<String, dynamic>>> fetchGelanggangs() async {
    try {
      final json = await _get(
        '/gelanggangs?populate[event]=true&pagination[pageSize]=100',
      );
      if (json is Map && json['data'] is List) {
        return (json['data'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  // Fetch Active Event info from live API
  Future<Map<String, dynamic>?> fetchActiveEvent() async {
    try {
      final json = await _get('/events?populate=*');
      if (json is Map &&
          json['data'] is List &&
          (json['data'] as List).isNotEmpty) {
        return Map<String, dynamic>.from((json['data'] as List).first as Map);
      }
    } catch (_) {}
    return null;
  }

  static List<double> _parseNilaiJuriMap(dynamic raw) {
    dynamic source = raw;
    if (source is String && source.trim().isNotEmpty) {
      try {
        source = jsonDecode(source);
      } catch (_) {
        return const [];
      }
    }
    if (source is List) {
      return source
          .map((v) => v is num ? v.toDouble() : double.tryParse(v.toString()))
          .whereType<double>()
          .toList();
    }
    if (source is! Map) return const [];
    final List<({int idx, double val})> entries = [];
    for (final e in source.entries) {
      final numVal = e.value is num
          ? (e.value as num).toDouble()
          : double.tryParse(e.value?.toString() ?? '');
      if (numVal == null) continue;
      final digits = RegExp(r'\d+').firstMatch(e.key.toString());
      final idx = digits != null ? (int.tryParse(digits.group(0)!) ?? 99) : 99;
      entries.add((idx: idx, val: numVal));
    }
    entries.sort((a, b) => a.idx.compareTo(b.idx));
    return entries.map((e) => e.val).toList();
  }

  // Fetch official finalized scores, per-judge scores, time, and stdDev keyed
  // strictly by unique participant identity (`doc:<documentId>` or `id:<id>`).
  Future<Map<String, FinalizedScoreDetail>>
  fetchFinalizedScoreDetailsByPeserta() async {
    final Map<String, FinalizedScoreDetail> results = {};
    try {
      final json = await _get(
        '/score-akhirs?populate[peserta]=true&pagination[pageSize]=100&sort=updatedAt:desc',
      );
      if (json is Map && json['data'] is List) {
        for (final raw in (json['data'] as List)) {
          if (raw is! Map) continue;
          final peserta = raw['peserta'];
          final akumulasi = raw['akumulasi'];
          if (peserta is! Map || akumulasi is! num) continue;
          final docId = peserta['documentId']?.toString().trim() ?? '';
          final id = peserta['id']?.toString().trim() ?? '';
          final score = akumulasi.toDouble();
          final rawStd = raw['standar_daviasi'] ?? raw['standar_deviasi'];
          final juriScores = _parseNilaiJuriMap(raw['nilai_juri']);
          // Always recompute exact SD from nilai_juri when >= 2 judges exist
          // because Strapi's decimal field may round small values (< 0.005) to 0.
          final stdDev = juriScores.length >= 2
              ? FinalizedScoreDetail.computeStdDev(juriScores)
              : (rawStd is num ? rawStd.toDouble() : 0.0);
          final rawTime = raw['akurasi_waktu']?.toString().trim();
          final detail = FinalizedScoreDetail(
            score: score,
            stdDev: stdDev,
            juriScores: juriScores,
            performanceTime: (rawTime != null && rawTime.isNotEmpty)
                ? rawTime
                : null,
          );
          if (docId.isNotEmpty) {
            results.putIfAbsent('doc:$docId', () => detail);
          } else if (id.isNotEmpty) {
            results.putIfAbsent('id:$id', () => detail);
          }
        }
      }
    } catch (_) {}
    return results;
  }

  Future<Map<String, double>> fetchFinalizedScoresByPeserta() async {
    final details = await fetchFinalizedScoreDetailsByPeserta();
    return details.map((key, value) => MapEntry(key, value.score));
  }

  // Post official Score Akhir (final match summary) to live Strapi API
  Future<bool> postScoreAkhir({
    required String athleteDocId,
    required Map<String, double> nilaiJuri,
    required double standarDeviasi,
    required double akumulasi,
    required String akurasiWaktu,
    String? poolDocId,
  }) async {
    if (athleteDocId.isEmpty) return false;
    try {
      final uri = Uri.parse('$baseApiUrl/score-akhirs');
      final dataMap = <String, dynamic>{
        'peserta': athleteDocId,
        'nilai_juri': nilaiJuri,
        'standar_daviasi': double.parse(standarDeviasi.toStringAsFixed(9)),
        'akumulasi': double.parse(akumulasi.toStringAsFixed(4)),
        'akurasi_waktu': akurasiWaktu,
      };
      if (poolDocId != null && poolDocId.isNotEmpty) {
        dataMap['pool'] = poolDocId;
      }

      final response = await _client
          .post(
            uri,
            headers: _headers(isJson: true),
            body: jsonEncode({'data': dataMap}),
          )
          .timeout(_timeout);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  // Post Score to live API
  Future<bool> postScore({
    required String athleteDocId,
    required String penilai,
    required double nilai,
    required String keterangan,
    String? jurusKe,
    String? poolDocId,
  }) async {
    try {
      final uri = Uri.parse('$baseApiUrl/scores');
      final dataMap = <String, dynamic>{
        'peserta': athleteDocId,
        'pool': poolDocId,
        'waktu': '',
        'penilai': penilai,
        'nilai': nilai,
        'keterangan': keterangan,
      };
      if (jurusKe != null) {
        dataMap['jurus_ke'] = jurusKe;
      }

      final response = await _client
          .post(
            uri,
            headers: _headers(isJson: true),
            body: jsonEncode({'data': dataMap}),
          )
          .timeout(_timeout);
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  /// Fetch all live sync records (stored as Strapi Drafts so Published scores
  /// remain clean) for a specific canonical arena code.
  Future<List<Map<String, dynamic>>> fetchSyncRecords(String arenaCode) async {
    try {
      final prefix = Uri.encodeQueryComponent('sync|$arenaCode|');
      final json = await _get(
        '/scores?status=draft&filters[penilai][\$startsWith]=$prefix&sort=updatedAt:desc,id:desc&pagination[pageSize]=50',
      );
      if (json is Map && json['data'] is List) {
        return (json['data'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  /// Upsert a single sync state record keyed by [syncKey] (stored in `penilai`)
  /// as a Strapi **Draft** (`status=draft`) so Published official scores stay
  /// completely clean. Human-readable text is written to `keterangan`, while
  /// the compact JSON sync payload is stored in the unused `gerakan_ke` field.
  /// Returns the Strapi `documentId` if successful, or null on failure.
  Future<String?> upsertSyncRecord({
    required String syncKey,
    required double nilai,
    required String waktu,
    required String keterangan,
    required String syncPayload,
    String? existingDocId,
  }) async {
    final safeKeterangan = keterangan.length > 255
        ? keterangan.substring(0, 255)
        : keterangan;
    final safePayload = syncPayload.length > 255
        ? syncPayload.substring(0, 255)
        : syncPayload;
    final payload = jsonEncode({
      'data': {
        'penilai': syncKey,
        'nilai': nilai,
        'waktu': waktu,
        'keterangan': safeKeterangan,
        'gerakan_ke': safePayload,
      },
    });

    try {
      String? targetDocId = existingDocId;
      if (targetDocId == null) {
        final encodedKey = Uri.encodeQueryComponent(syncKey);
        final existing = await _get(
          '/scores?status=draft&filters[penilai][\$eq]=$encodedKey&sort=updatedAt:desc,id:desc&pagination[limit]=1',
        );
        if (existing is Map &&
            existing['data'] is List &&
            (existing['data'] as List).isNotEmpty) {
          final first = (existing['data'] as List).first;
          if (first is Map) {
            targetDocId = first['documentId']?.toString();
          }
        }
      }

      if (targetDocId != null && targetDocId.isNotEmpty) {
        final putUri = Uri.parse(
          '$baseApiUrl/scores/$targetDocId?status=draft',
        );
        final int t0 = DateTime.now().toUtc().millisecondsSinceEpoch;
        final putRes = await _client
            .put(putUri, headers: _headers(isJson: true), body: payload)
            .timeout(_timeout);
        final int t1 = DateTime.now().toUtc().millisecondsSinceEpoch;
        final serverDate = _parseHttpDate(putRes.headers['date']);
        if (serverDate != null) {
          lastServerTime = serverDate;
          lastRequestMidpointMs = (t0 + t1) ~/ 2;
          lastRequestRttMs = t1 - t0;
        }
        if (putRes.statusCode >= 200 && putRes.statusCode < 300) {
          final decoded = jsonDecode(putRes.body);
          if (decoded is Map && decoded['data'] is Map) {
            final updatedAtRaw = decoded['data']['updatedAt']?.toString();
            final updatedAtMs = updatedAtRaw != null
                ? DateTime.tryParse(
                    updatedAtRaw,
                  )?.toUtc().millisecondsSinceEpoch
                : null;
            if (updatedAtMs != null) {
              lastExactServerTimeMs = updatedAtMs;
              lastExactServerMidpointMs = (t0 + t1) ~/ 2;
            }
            return decoded['data']['documentId']?.toString() ?? targetDocId;
          }
          return targetDocId;
        }
        if (putRes.statusCode != 404) {
          return null;
        }
      }

      final postUri = Uri.parse('$baseApiUrl/scores?status=draft');
      final int t0 = DateTime.now().toUtc().millisecondsSinceEpoch;
      final postRes = await _client
          .post(postUri, headers: _headers(isJson: true), body: payload)
          .timeout(_timeout);
      final int t1 = DateTime.now().toUtc().millisecondsSinceEpoch;
      final serverDate = _parseHttpDate(postRes.headers['date']);
      if (serverDate != null) {
        lastServerTime = serverDate;
        lastRequestMidpointMs = (t0 + t1) ~/ 2;
        lastRequestRttMs = t1 - t0;
      }
      if (postRes.statusCode >= 200 && postRes.statusCode < 300) {
        final decoded = jsonDecode(postRes.body);
        if (decoded is Map && decoded['data'] is Map) {
          final updatedAtRaw = decoded['data']['updatedAt']?.toString();
          final updatedAtMs = updatedAtRaw != null
              ? DateTime.tryParse(updatedAtRaw)?.toUtc().millisecondsSinceEpoch
              : null;
          if (updatedAtMs != null) {
            lastExactServerTimeMs = updatedAtMs;
            lastExactServerMidpointMs = (t0 + t1) ~/ 2;
          }
          return decoded['data']['documentId']?.toString();
        }
      }
    } catch (_) {}
    return null;
  }
}
