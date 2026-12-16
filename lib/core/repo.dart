import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'client_code.dart';
import 'models.dart';
import 'parse.dart';

/// A picture or video the admin picked for an ad, not uploaded yet.
class AdUpload {
  final Uint8List bytes;
  final String ext; // jpg, png, webp, mp4
  final String name;
  const AdUpload(this.bytes, this.ext, this.name);

  bool get isVideo => ext == 'mp4';
  String get type => isVideo ? 'video' : 'image';
  String get contentType => switch (ext) {
        'mp4' => 'video/mp4',
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => 'image/jpeg',
      };
}

/// Result of a client trying to add a track.
enum AddTrackResult { added, claimed, alreadyMine, ownedByOther, invalid }

/// Result of a staff scan in the warehouse.
enum ScanKind { accepted, acceptedNoBatch, duplicate, late, invalid }

class ScanResult {
  final ScanKind kind;
  final String code;
  final Track? track; // state after the scan
  final TrackStatus? before;
  ScanResult(this.kind, this.code, {this.track, this.before});
}

class Repo {
  Repo._();
  static final Repo i = Repo._();

  final db = FirebaseFirestore.instance;
  FirebaseAuth get auth => FirebaseAuth.instance;

  CollectionReference<Map<String, dynamic>> get users => db.collection('users');
  CollectionReference<Map<String, dynamic>> get tracks => db.collection('tracks');
  CollectionReference<Map<String, dynamic>> get packages => db.collection('packages');
  CollectionReference<Map<String, dynamic>> get batches => db.collection('batches');
  DocumentReference<Map<String, dynamic>> get settingsDoc => db.collection('settings').doc('app');

  String get uid => auth.currentUser!.uid;

  // ---------------------------------------------------------------- users

  Stream<AppUser?> watchMe() {
    return users.doc(uid).snapshots().map((d) => d.exists ? AppUser.fromDoc(d) : null);
  }

  CollectionReference<Map<String, dynamic>> get codes => db.collection('codes');

  /// Creates the client profile. The client code is the first name in Latin +
  /// the last 4 phone digits (ABU4433). A `codes/{code}` document reserves it
  /// in the same transaction, so two clients can never get the same code;
  /// on a clash the next free one is taken (ABU4433-2, ABU4433-3 …).
  Future<String?> createProfile(
      {required String name, required String phone, String country = '', String city = '', required String lang}) async {
    final u = auth.currentUser!;
    final base = baseClientCode(name, phone);
    return db.runTransaction<String?>((tx) async {
      final me = await tx.get(users.doc(u.uid));
      if (me.exists) return me.data()?['code'] as String?;
      String? code;
      for (final c in codeCandidates(base)) {
        final taken = await tx.get(codes.doc(c));
        if (!taken.exists || taken.data()?['uid'] == u.uid) {
          code = c;
          break;
        }
      }
      if (code == null) throw StateError('No free client code for $base');
      tx.set(codes.doc(code), {'uid': u.uid});
      tx.set(users.doc(u.uid), {
        'code': code,
        'name': name.trim(),
        'phone': phone.trim(),
        'country': country.trim(),
        'city': city.trim(),
        'email': u.email ?? '',
        'lang': lang,
        'role': 'client',
        'fcmTokens': <String>[],
        'createdAt': FieldValue.serverTimestamp(),
      });
      return code;
    });
  }

  /// Deletes the client's account: profile, reserved code and Google login.
  /// Parcel history stays for the company's records (stated in the privacy policy).
  /// Google asks the user to confirm the account first, because deleting a
  /// login needs a fresh sign-in.
  /// Email accounts confirm with their [password] instead.
  Future<void> deleteMyAccount(AppUser me, {required bool web, String? password}) async {
    final u = auth.currentUser!;
    if (password != null) {
      await u.reauthenticateWithCredential(EmailAuthProvider.credential(email: u.email!, password: password));
    } else {
      final provider = GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'});
      await (web ? u.reauthenticateWithPopup(provider) : u.reauthenticateWithProvider(provider));
    }
    final wb = db.batch();
    wb.delete(users.doc(u.uid));
    if (me.code.isNotEmpty && !me.code.startsWith('AB-')) wb.delete(codes.doc(me.code));
    await wb.commit();
    await u.delete();
  }

  /// True for accounts that sign in with email + password only.
  bool get isEmailAccount {
    final ids = auth.currentUser?.providerData.map((p) => p.providerId).toSet() ?? {};
    return ids.contains('password') && !ids.contains('google.com');
  }

  Future<void> updateProfile(Map<String, dynamic> data) => users.doc(uid).update(data);

  Future<void> addFcmToken(String token) =>
      users.doc(uid).update({'fcmTokens': FieldValue.arrayUnion([token])});

  /// Accepts new codes ("ABU4433", "abu4433", a Russian-layout scan "ФИГ4433")
  /// and the older numbered ones ("AB-0001" or just "1").
  Future<AppUser?> findClientByCode(String code) async {
    final norm = fixKeyboardLayout(code.trim().replaceAll(' ', ''));
    Future<AppUser?> exact(String c) async {
      final q = await users.where('code', isEqualTo: c).limit(1).get();
      return q.docs.isEmpty ? null : AppUser.fromDoc(q.docs.first);
    }

    final hit = await exact(norm);
    if (hit != null) return hit;
    final m = RegExp(r'^(AB-?)?(\d{1,6})$').firstMatch(norm);
    return m == null ? null : exact('AB-${m.group(2)!.padLeft(4, '0')}');
  }

  Future<AppUser?> getUser(String uid) async {
    final d = await users.doc(uid).get();
    return d.exists ? AppUser.fromDoc(d) : null;
  }

  /// One page of users, newest first. Reads only [limit] documents, so opening
  /// the Clients page stays cheap even with thousands of clients.
  Future<(List<AppUser>, DocumentSnapshot<Map<String, dynamic>>?)> clientsPage({
    DocumentSnapshot<Map<String, dynamic>>? after,
    int limit = 50,
  }) async {
    var q = users.orderBy('createdAt', descending: true).limit(limit);
    if (after != null) q = q.startAfterDocument(after);
    final s = await q.get();
    return (s.docs.map(AppUser.fromDoc).toList(), s.docs.length < limit ? null : s.docs.last);
  }

  /// Server-side search by client code (AB-0001 or just 1), phone or name prefix.
  /// Each query is limited, so a search costs at most a few dozen reads.
  Future<List<AppUser>> searchClients(String raw) async {
    final q = raw.trim();
    if (q.isEmpty) return [];
    final found = <String, AppUser>{};
    Future<void> run(Query<Map<String, dynamic>> query) async {
      for (final d in (await query.limit(20).get()).docs) {
        found[d.id] = AppUser.fromDoc(d);
      }
    }

    Future<void> prefix(String field, String p) =>
        run(users.where(field, isGreaterThanOrEqualTo: p).where(field, isLessThan: '$p'));

    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    final codeMatch = RegExp(r'^(AB-?)?(\d{1,6})$', caseSensitive: false).firstMatch(q.replaceAll(' ', ''));
    if (codeMatch != null) {
      await run(users.where('code', isEqualTo: 'AB-${codeMatch.group(2)!.padLeft(4, '0')}'));
    }
    // New-style codes: "ABU", "abu44", "ABU4433-2", or typed on the Russian layout.
    final asCode = fixKeyboardLayout(q.replaceAll(' ', ''));
    if (RegExp(r'^[A-Z]{2,}\d{0,4}(-\d+)?$').hasMatch(asCode)) {
      await prefix('code', asCode);
    }
    if (digits.length >= 4) {
      // Phones are stored as typed, usually "+7..." — try the common shapes.
      final tail = digits.startsWith('8') || digits.startsWith('7') ? digits.substring(1) : digits;
      for (final p in {q, '+$digits', '+7$tail', '8$tail', digits}) {
        await prefix('phone', p);
      }
    }
    if (RegExp(r'[^\d\s+()-]').hasMatch(q) && codeMatch == null) {
      final cap = q[0].toUpperCase() + q.substring(1);
      for (final p in {q, cap, q.toLowerCase()}) {
        await prefix('name', p);
      }
    }
    final list = found.values.toList()..sort((a, b) => a.code.compareTo(b.code));
    return list;
  }

  Future<void> setRole(String uid, Role role) => users.doc(uid).update({'role': role.name});

  // ---------------------------------------------------------------- settings

  Stream<AppSettings> watchSettings() =>
      settingsDoc.snapshots().map((d) => AppSettings.fromMap(d.data()));

  Future<void> saveSettings(AppSettings s) => settingsDoc.set({
        'pricePerKg': s.pricePerKg,
        'whatsapp': s.whatsapp,
        'holdDays': s.holdDays,
      }, SetOptions(merge: true));

  // ---------------------------------------------------------------- ads

  CollectionReference<Map<String, dynamic>> get ads => db.collection('ads');

  /// All ads, newest first (admin page).
  Stream<List<Ad>> watchAds() => ads.snapshots().map((s) {
        final list = s.docs.map(Ad.fromDoc).toList();
        list.sort((a, b) => (b.createdAt ?? DateTime(9999)).compareTo(a.createdAt ?? DateTime(9999)));
        return list;
      });

  /// Ads clients should see, oldest first so the rotation order is stable.
  Stream<List<Ad>> watchActiveAds() => ads.where('active', isEqualTo: true).snapshots().map((s) {
        final list = s.docs.map(Ad.fromDoc).toList();
        list.sort((a, b) => (a.createdAt ?? DateTime(9999)).compareTo(b.createdAt ?? DateTime(9999)));
        return list;
      });

  /// Saves an ad. With [upload] the picture/video is first put into Firebase
  /// Storage (`ads/{id}/…`); the file it replaces (or [removeMedia]) is deleted.
  Future<void> saveAd(Ad ad, {AdUpload? upload, bool removeMedia = false, void Function(double)? onProgress}) async {
    final isNew = ad.id.isEmpty;
    final id = isNew ? ads.doc().id : ad.id;
    var next = ad.copyWith(id: id);
    if (upload != null) {
      final path = 'ads/$id/${DateTime.now().millisecondsSinceEpoch}.${upload.ext}';
      final ref = FirebaseStorage.instance.ref(path);
      final task = ref.putData(upload.bytes, SettableMetadata(contentType: upload.contentType));
      final sub = task.snapshotEvents.listen((s) {
        if (s.totalBytes > 0) onProgress?.call(s.bytesTransferred / s.totalBytes);
      });
      try {
        await task;
      } finally {
        await sub.cancel();
      }
      next = next.copyWith(media: await ref.getDownloadURL(), mediaType: upload.type, mediaPath: path);
    } else if (removeMedia) {
      next = next.copyWith(media: '', mediaType: '', mediaPath: '');
    }
    if (isNew) {
      await ads.doc(id).set({...next.toMap(), 'createdAt': FieldValue.serverTimestamp()});
    } else {
      await ads.doc(id).set(next.toMap(), SetOptions(merge: true));
    }
    if (ad.mediaPath.isNotEmpty && ad.mediaPath != next.mediaPath) await _deleteFile(ad.mediaPath);
  }

  Future<void> setAdActive(Ad ad, bool active) => ads.doc(ad.id).update({'active': active});

  Future<void> deleteAd(Ad ad) async {
    await ads.doc(ad.id).delete();
    if (ad.mediaPath.isNotEmpty) await _deleteFile(ad.mediaPath);
  }

  Future<void> _deleteFile(String path) async {
    try {
      await FirebaseStorage.instance.ref(path).delete();
    } catch (_) {} // already gone — fine
  }

  // ---------------------------------------------------------------- client tracks

  Stream<List<Track>> watchMyTracks() => tracks.where('owner', isEqualTo: uid).snapshots().map((s) {
        final list = s.docs.map(Track.fromDoc).toList();
        list.sort((a, b) => (b.updatedAt ?? b.createdAt ?? DateTime(0))
            .compareTo(a.updatedAt ?? a.createdAt ?? DateTime(0)));
        return list;
      });

  Stream<List<Package>> watchMyPackages() => packages
      .where('owner', isEqualTo: uid)
      .snapshots()
      .map((s) => s.docs.map(Package.fromDoc).toList());

  Stream<Package?> watchPackage(String id) =>
      packages.doc(id).snapshots().map((d) => d.exists ? Package.fromDoc(d) : null);

  Future<AddTrackResult> addTrack(String raw, AppUser me) async {
    final code = normalizeTrack(raw);
    if (!isValidTrack(code)) return AddTrackResult.invalid;
    final ref = tracks.doc(code);
    return db.runTransaction<AddTrackResult>((tx) async {
      final d = await tx.get(ref);
      final owner = {
        'owner': me.uid,
        'ownerCode': me.code,
        'ownerName': me.name,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (!d.exists) {
        tx.set(ref, {
          ...owner,
          'status': TrackStatus.registered.name,
          'pieces': 1,
          'createdAt': FieldValue.serverTimestamp(),
        });
        return AddTrackResult.added;
      }
      final cur = d.data()!['owner'];
      if (cur == me.uid) return AddTrackResult.alreadyMine;
      if (cur != null) return AddTrackResult.ownedByOther;
      tx.update(ref, owner);
      return AddTrackResult.claimed;
    });
  }

  Future<void> deleteMyTrack(String code) => tracks.doc(code).delete();

  // ---------------------------------------------------------------- warehouse scan

  /// Marks a track as accepted in the Karabulak warehouse. Repeated scans are
  /// reported as duplicates and change nothing.
  Future<ScanResult> scan(String raw) async {
    final code = normalizeTrack(raw);
    if (!isValidTrack(code)) return ScanResult(ScanKind.invalid, code);
    final ref = tracks.doc(code);
    return db.runTransaction<ScanResult>((tx) async {
      final d = await tx.get(ref);
      if (d.exists) {
        final t = Track.fromDoc(d);
        if (t.status == TrackStatus.accepted) {
          return ScanResult(ScanKind.duplicate, code, track: t, before: t.status);
        }
        if (t.status.index > TrackStatus.accepted.index) {
          return ScanResult(ScanKind.late, code, track: t, before: t.status);
        }
        final noBatch = t.batch == null;
        tx.update(ref, {
          'status': TrackStatus.accepted.name,
          'prevStatus': t.status.name,
          'acceptedAt': FieldValue.serverTimestamp(),
          'acceptedBy': uid,
          'updatedAt': FieldValue.serverTimestamp(),
          if (noBatch) 'notInBatch': true,
        });
        return ScanResult(noBatch ? ScanKind.acceptedNoBatch : ScanKind.accepted, code,
            track: t, before: t.status);
      }
      tx.set(ref, {
        'status': TrackStatus.accepted.name,
        'prevStatus': null,
        'notInBatch': true,
        'pieces': 1,
        'acceptedAt': FieldValue.serverTimestamp(),
        'acceptedBy': uid,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return ScanResult(ScanKind.acceptedNoBatch, code);
    });
  }

  /// Reverts an accidental scan (only while the track is still "accepted").
  Future<void> undoScan(String code) async {
    final ref = tracks.doc(code);
    await db.runTransaction((tx) async {
      final d = await tx.get(ref);
      if (!d.exists) return;
      final t = Track.fromDoc(d);
      if (t.status != TrackStatus.accepted) return;
      final prev = d.data()!['prevStatus'] as String?;
      if (prev == null && t.owner == null) {
        // It was created by this scan and nobody owns it: remove completely.
        tx.delete(ref);
        return;
      }
      tx.update(ref, {
        'status': prev ?? TrackStatus.registered.name,
        'acceptedAt': FieldValue.delete(),
        'acceptedBy': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Stream<List<Track>> watchAccepted() => tracks
      .where('status', isEqualTo: TrackStatus.accepted.name)
      .snapshots()
      .map((s) => s.docs.map(Track.fromDoc).toList());

  /// Staff attaches an ownerless track to a client.
  Future<void> assignOwner(String code, AppUser client) => tracks.doc(code).update({
        'owner': client.uid,
        'ownerCode': client.code,
        'ownerName': client.name,
        'updatedAt': FieldValue.serverTimestamp(),
      });

  // ---------------------------------------------------------------- weighing & pickup

  DocumentReference<Map<String, dynamic>> get listCounter => db.collection('counters').doc('pickupList');

  /// Bundles the client's accepted tracks into one package that is ready for
  /// pickup and gives it the next number of the pickup list (70, 71 …).
  Future<int> makePackage({
    required String owner,
    required String ownerCode,
    required String ownerName,
    required List<String> trackCodes,
    required double kg,
    required int price,
    required String place,
    required int pieces,
  }) {
    return db.runTransaction<int>((tx) async {
      final c = await tx.get(listCounter);
      final no = (c.data()?['next'] ?? 1) as int;
      final p = packages.doc();
      tx.set(listCounter, {'next': no + 1});
      tx.set(p, {
        'owner': owner,
        'ownerCode': ownerCode,
        'ownerName': ownerName,
        'tracks': trackCodes,
        'kg': kg,
        'price': price,
        'place': place.trim(),
        'pieces': pieces,
        'listNo': no,
        'status': 'ready',
        'readyAt': FieldValue.serverTimestamp(),
        'weighedBy': uid,
        'remindersSent': 0,
      });
      for (final code in trackCodes) {
        tx.update(tracks.doc(code), {
          'status': TrackStatus.ready.name,
          'packageId': p.id,
          'readyAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      return no;
    });
  }

  /// Fix a weighed package (wrong kg, place or price).
  Future<void> updatePackage(String id, {required double kg, required String place, required int price}) =>
      packages.doc(id).update({'kg': kg, 'place': place.trim(), 'price': price});

  /// The number the next weighed package will get.
  Future<int> nextListNo() async => ((await listCounter.get()).data()?['next'] ?? 1) as int;

  /// Start a new pickup list from [start] (1 by default).
  Future<void> resetListNo([int start = 1]) => listCounter.set({'next': start});

  Future<List<Package>> readyPackagesOf(String owner) async {
    final q = await packages.where('owner', isEqualTo: owner).get();
    return q.docs.map(Package.fromDoc).where((p) => p.status == 'ready').toList();
  }

  /// Client paid remotely; the goods stay in the warehouse until pickup.
  Future<void> markPaid(List<Package> list) async {
    final wb = db.batch();
    for (final p in list) {
      wb.update(packages.doc(p.id), {'paid': p.price, 'paidAt': FieldValue.serverTimestamp(), 'paidBy': uid});
    }
    await wb.commit();
  }

  /// Undo a payment marked by mistake.
  Future<void> unmarkPaid(List<Package> list) async {
    final wb = db.batch();
    for (final p in list) {
      wb.update(packages.doc(p.id), {
        'paid': FieldValue.delete(),
        'paidAt': FieldValue.delete(),
        'paidBy': FieldValue.delete(),
      });
    }
    await wb.commit();
  }

  Future<void> issuePackages(List<Package> list) => _closePackages(list, 'issued');

  Future<void> sellPackage(Package p) => _closePackages([p], 'sold');

  Future<void> _closePackages(List<Package> list, String status) async {
    final wb = db.batch();
    for (final p in list) {
      wb.update(packages.doc(p.id), {
        'status': status,
        'issuedAt': FieldValue.serverTimestamp(),
        'issuedBy': uid,
        if (status == 'issued' && !p.isPaid) 'paid': p.price,
      });
      for (final c in p.tracks) {
        wb.update(tracks.doc(c), {
          'status': status,
          'issuedAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    }
    await wb.commit();
  }

  Stream<List<Package>> watchByTimeRange(String field, DateTime from, DateTime to) => packages
      .where(field, isGreaterThanOrEqualTo: Timestamp.fromDate(from))
      .where(field, isLessThan: Timestamp.fromDate(to))
      .snapshots()
      .map((s) => s.docs.map(Package.fromDoc).toList());

  /// Packages paid remotely since [since] (only these have a paidAt field).
  Stream<List<Package>> watchPaidSince(DateTime since) => packages
      .where('paidAt', isGreaterThanOrEqualTo: Timestamp.fromDate(since))
      .snapshots()
      .map((s) => s.docs.map(Package.fromDoc).toList());

  Stream<List<Package>> watchReady() => packages
      .where('status', isEqualTo: 'ready')
      .snapshots()
      .map((s) => s.docs.map(Package.fromDoc).toList());

  // ---------------------------------------------------------------- batches

  Stream<List<Batch>> watchBatches() => batches
      .orderBy('createdAt', descending: true)
      .limit(100)
      .snapshots()
      .map((s) => s.docs.map(Batch.fromDoc).toList());

  /// Uploads a parsed batch. Never moves a track backwards (e.g. an already
  /// accepted track stays accepted) and never overwrites the owner.
  Future<int> uploadBatch(
    ParsedBatch p, {
    required TrackStatus status,
    double chinaKg = 0,
    void Function(int done, int total)? onProgress,
  }) async {
    final codes = p.pieces.keys.toList();
    final existing = <String, Track>{};
    for (var i = 0; i < codes.length; i += 30) {
      final chunk = codes.sublist(i, i + 30 > codes.length ? codes.length : i + 30);
      final q = await tracks.where(FieldPath.documentId, whereIn: chunk).get();
      for (final d in q.docs) {
        existing[d.id] = Track.fromDoc(d);
      }
      onProgress?.call(i ~/ 2, codes.length);
    }
    final stamp = status == TrackStatus.china ? 'chinaAt' : 'almatyAt';
    var written = 0;
    for (var i = 0; i < codes.length; i += 400) {
      final wb = db.batch();
      for (final c in codes.sublist(i, i + 400 > codes.length ? codes.length : i + 400)) {
        final cur = existing[c];
        final forward = cur == null || cur.status.index < status.index;
        wb.set(
          tracks.doc(c),
          {
            'batch': p.code,
            'pieces': p.pieces[c],
            if (forward) 'status': status.name,
            if (forward) stamp: FieldValue.serverTimestamp(),
            if (cur == null) 'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
        written++;
      }
      await wb.commit();
      onProgress?.call(codes.length ~/ 2 + written ~/ 2, codes.length);
    }
    await batches.doc(p.code).set({
      'code': p.code,
      'count': p.uniqueCount,
      'pieces': p.totalLines,
      'chinaKg': chinaKg,
      'status': status.name,
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    return written;
  }

  /// Moves every "china" track of a batch to "almaty".
  Future<int> markBatchAlmaty(String batchCode) async {
    final q = await tracks.where('batch', isEqualTo: batchCode).get();
    final todo = q.docs.where((d) {
      final s = parseStatus(d.data()['status']);
      return s.index < TrackStatus.almaty.index;
    }).toList();
    for (var i = 0; i < todo.length; i += 400) {
      final wb = db.batch();
      for (final d in todo.sublist(i, i + 400 > todo.length ? todo.length : i + 400)) {
        wb.update(d.reference, {
          'status': TrackStatus.almaty.name,
          'almatyAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      await wb.commit();
    }
    await batches.doc(batchCode).update({'status': TrackStatus.almaty.name});
    return todo.length;
  }

  Future<List<Track>> tracksOfBatch(String batchCode) async {
    final q = await tracks.where('batch', isEqualTo: batchCode).get();
    return q.docs.map(Track.fromDoc).toList();
  }

  Future<List<Track>> tracksOfOwner(String owner) async {
    final q = await tracks.where('owner', isEqualTo: owner).get();
    return q.docs.map(Track.fromDoc).toList();
  }

  Future<Track?> findTrack(String raw) async {
    final d = await tracks.doc(normalizeTrack(raw)).get();
    return d.exists ? Track.fromDoc(d) : null;
  }

  // ---------------------------------------------------------------- stats

  Future<int> countTracks(TrackStatus s) async {
    final r = await tracks.where('status', isEqualTo: s.name).count().get();
    return r.count ?? 0;
  }

  Future<int> countClients() async {
    final r = await users.where('role', isEqualTo: 'client').count().get();
    return r.count ?? 0;
  }

  Future<List<Package>> packagesClosedSince(DateTime since) async {
    final q = await packages.where('issuedAt', isGreaterThanOrEqualTo: Timestamp.fromDate(since)).get();
    return q.docs.map(Package.fromDoc).toList();
  }
}
