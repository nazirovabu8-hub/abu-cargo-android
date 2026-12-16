import 'package:cloud_firestore/cloud_firestore.dart';

/// Lifecycle of a single track code.
///
/// registered → china → almaty → accepted → ready → issued
///                                              └→ sold (not picked up in time)
enum TrackStatus { registered, china, almaty, accepted, ready, issued, sold }

TrackStatus parseStatus(String? s) =>
    TrackStatus.values.firstWhere((e) => e.name == s, orElse: () => TrackStatus.registered);

enum Role { client, assistant, admin }

Role parseRole(String? s) => Role.values.firstWhere((e) => e.name == s, orElse: () => Role.client);

DateTime? _ts(dynamic v) => v is Timestamp ? v.toDate() : null;

class AppUser {
  final String uid;
  final String code; // e.g. ABU4433 (older clients: AB-0001)
  final String name;
  final String phone;
  final String email;
  final String lang;
  final Role role;

  AppUser({
    required this.uid,
    required this.code,
    required this.name,
    required this.phone,
    required this.email,
    required this.lang,
    required this.role,
  });

  bool get isStaff => role != Role.client;
  bool get isAdmin => role == Role.admin;

  factory AppUser.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return AppUser(
      uid: d.id,
      code: m['code'] ?? '',
      name: m['name'] ?? '',
      phone: m['phone'] ?? '',
      email: m['email'] ?? '',
      lang: m['lang'] ?? 'ru',
      role: parseRole(m['role']),
    );
  }
}

class Track {
  final String code;
  final String? owner;
  final String ownerCode;
  final String ownerName;
  final String? batch;
  final int pieces;
  final TrackStatus status;
  final String? packageId;
  final bool notInBatch;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? chinaAt;
  final DateTime? almatyAt;
  final DateTime? acceptedAt;
  final DateTime? readyAt;
  final DateTime? issuedAt;
  final TrackStatus? prevStatus;

  Track({
    required this.code,
    this.owner,
    this.ownerCode = '',
    this.ownerName = '',
    this.batch,
    this.pieces = 1,
    required this.status,
    this.packageId,
    this.notInBatch = false,
    this.createdAt,
    this.updatedAt,
    this.chinaAt,
    this.almatyAt,
    this.acceptedAt,
    this.readyAt,
    this.issuedAt,
    this.prevStatus,
  });

  factory Track.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Track(
      code: d.id,
      owner: m['owner'],
      ownerCode: m['ownerCode'] ?? '',
      ownerName: m['ownerName'] ?? '',
      batch: m['batch'],
      pieces: (m['pieces'] ?? 1) as int,
      status: parseStatus(m['status']),
      packageId: m['packageId'],
      notInBatch: m['notInBatch'] == true,
      createdAt: _ts(m['createdAt']),
      updatedAt: _ts(m['updatedAt']),
      chinaAt: _ts(m['chinaAt']),
      almatyAt: _ts(m['almatyAt']),
      acceptedAt: _ts(m['acceptedAt']),
      readyAt: _ts(m['readyAt']),
      issuedAt: _ts(m['issuedAt']),
      prevStatus: m['prevStatus'] == null ? null : parseStatus(m['prevStatus']),
    );
  }
}

/// One client's weighed bundle of tracks, waiting for pickup.
class Package {
  final String id;
  final String owner;
  final String ownerCode;
  final String ownerName;
  final List<String> tracks;
  final double kg;
  final int price;
  final String status; // ready | issued | sold
  final DateTime? readyAt;
  final DateTime? issuedAt;

  /// Number in the pickup list (70, 71 …), assigned in weighing order.
  final int listNo;

  /// Where it lies in the warehouse, as staff writes it: "3", "9Ш", "6С".
  final String place;

  /// Total pieces (boxes) of all tracks in the package.
  final int pieces;

  /// Set when the client paid remotely and the goods are still in the warehouse.
  final DateTime? paidAt;
  bool get isPaid => paidAt != null;

  /// Amount actually received (stays the same if the price is edited later).
  final int? paidAmount;
  final String? paidBy;
  final String? issuedBy;

  Package({
    required this.id,
    required this.owner,
    required this.ownerCode,
    required this.ownerName,
    required this.tracks,
    required this.kg,
    required this.price,
    required this.status,
    this.readyAt,
    this.issuedAt,
    this.listNo = 0,
    this.place = '',
    this.pieces = 0,
    this.paidAt,
    this.paidAmount,
    this.paidBy,
    this.issuedBy,
  });

  /// Whole days since the package became ready.
  ///
  /// Calendar days in Kazakhstan time (UTC+5). Day 1 is the day after the package
  /// became ready; a new day starts at 06:00, so 22:00 Monday and 02:00 Tuesday
  /// both make Tuesday day 1. Same rule as functions/reminder.js.
  int daysWaiting(DateTime now) {
    if (readyAt == null) return 0;
    const hour = 3600000, day = 24 * hour, tz = 5 * hour, dayStart = 6 * hour;
    return (now.millisecondsSinceEpoch + tz) ~/ day - (readyAt!.millisecondsSinceEpoch + tz - dayStart) ~/ day;
  }

  /// Overdue only after 15:00 (Kazakhstan time) on the last day.
  bool isOverdue(DateTime now, int holdDays) {
    if (isPaid) return false; // paid goods are never sold
    final d = daysWaiting(now);
    if (d != holdDays) return d > holdDays;
    return now.toUtc().add(const Duration(hours: 5)).hour >= 15;
  }

  factory Package.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Package(
      id: d.id,
      owner: m['owner'] ?? '',
      ownerCode: m['ownerCode'] ?? '',
      ownerName: m['ownerName'] ?? '',
      tracks: List<String>.from(m['tracks'] ?? const []),
      kg: (m['kg'] ?? 0).toDouble(),
      price: (m['price'] ?? 0) as int,
      status: m['status'] ?? 'ready',
      readyAt: _ts(m['readyAt']),
      issuedAt: _ts(m['issuedAt']),
      listNo: (m['listNo'] ?? 0) as int,
      place: m['place'] ?? '',
      pieces: (m['pieces'] ?? (m['tracks'] as List?)?.length ?? 0) as int,
      paidAt: _ts(m['paidAt']),
      paidAmount: m['paid'] as int?,
      paidBy: m['paidBy'] as String?,
      issuedBy: m['issuedBy'] as String?,
    );
  }
}

class Batch {
  final String id;
  final String code;
  final int count;
  final int pieces;
  final double chinaKg;
  final String status;
  final DateTime? createdAt;

  Batch({
    required this.id,
    required this.code,
    required this.count,
    required this.pieces,
    required this.chinaKg,
    required this.status,
    this.createdAt,
  });

  factory Batch.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Batch(
      id: d.id,
      code: m['code'] ?? d.id,
      count: (m['count'] ?? 0) as int,
      pieces: (m['pieces'] ?? 0) as int,
      chinaKg: (m['chinaKg'] ?? 0).toDouble(),
      status: m['status'] ?? 'china',
      createdAt: _ts(m['createdAt']),
    );
  }
}

class AppSettings {
  final int pricePerKg;
  final String whatsapp;
  final int holdDays;

  const AppSettings({this.pricePerKg = 1700, this.whatsapp = '', this.holdDays = 4});

  factory AppSettings.fromMap(Map<String, dynamic>? m) => AppSettings(
        pricePerKg: (m?['pricePerKg'] ?? 1700) as int,
        whatsapp: m?['whatsapp'] ?? '',
        holdDays: (m?['holdDays'] ?? 4) as int,
      );
}

/// One advertisement banner shown on the client's main screen (`ads/{id}`).
class Ad {
  final String id;
  final String title;
  final String text;
  final int color; // ARGB
  final String link; // https://… or a WhatsApp number; empty = no button
  final String button;
  final bool active;
  final DateTime? createdAt;
  final String media; // download URL of a picture or video; empty = none
  final String mediaType; // 'image' | 'video'
  final String mediaPath; // Firebase Storage path, e.g. ads/{id}/1732791234.mp4

  const Ad({
    this.id = '',
    this.title = '',
    this.text = '',
    this.color = 0xFF1F6E9E,
    this.link = '',
    this.button = '',
    this.active = true,
    this.createdAt,
    this.media = '',
    this.mediaType = '',
    this.mediaPath = '',
  });

  bool get hasMedia => media.isNotEmpty;
  bool get isVideo => hasMedia && mediaType == 'video';

  factory Ad.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    return Ad(
      id: d.id,
      title: m['title'] ?? '',
      text: m['text'] ?? '',
      color: (m['color'] ?? 0xFF1F6E9E) as int,
      link: m['link'] ?? '',
      button: m['button'] ?? '',
      active: m['active'] ?? true,
      createdAt: _ts(m['createdAt']),
      media: m['media'] ?? '',
      mediaType: m['mediaType'] ?? '',
      mediaPath: m['mediaPath'] ?? '',
    );
  }

  Ad copyWith({
    String? id,
    bool? active,
    String? media,
    String? mediaType,
    String? mediaPath,
  }) =>
      Ad(
        id: id ?? this.id,
        title: title,
        text: text,
        color: color,
        link: link,
        button: button,
        active: active ?? this.active,
        createdAt: createdAt,
        media: media ?? this.media,
        mediaType: mediaType ?? this.mediaType,
        mediaPath: mediaPath ?? this.mediaPath,
      );

  Map<String, dynamic> toMap() => {
        'title': title,
        'text': text,
        'color': color,
        'link': link,
        'button': button,
        'active': active,
        'media': media,
        'mediaType': mediaType,
        'mediaPath': mediaPath,
      };
}
