// SPDX-License-Identifier: MPL-2.0
// Fasan Split – Stufe 1 der Sicherheit (docs/SICHERHEIT.md, 18.12.): account list and pairing answer must not be readable
// with secp256k1 keys alone (what a future quantum computer gets from the public key). Test relay only, invented names.
import 'dart:convert';
import 'dart:typed_data';

import 'package:fasan_split/collab/account_seal.dart';
import 'package:fasan_split/collab/crypto.dart';
import 'package:fasan_split/collab/group.dart' show kindData;
import 'package:fasan_split/collab/keys.dart';
import 'package:fasan_split/collab/nostr.dart';
import 'package:fasan_split/collab/pairing.dart';
import 'package:fasan_split/collab/service.dart';
import 'package:fasan_split/state/store.dart';
import 'package:fasan_split/ui/pairing_ui.dart' show qrFromPhoto;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as im;
import 'package:zxing2/qrcode.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _nip06 = 'leader monkey parrot ring guide accident before fence cannon height naive bean';

NostrEvent? _account(MemoryRelayHub hub, String pub) {
  for (final e in hub.stored) {
    if (e.pubkey == pub && e.tag('d') == 'fs:account:v1') return e;
  }
  return null;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<CollabService> phone(MemoryRelayHub hub, {Vault? vault}) async {
    final s = CollabService(store: BillStore.memory(), vault: vault ?? MemoryVault(), prefs: await SharedPreferences.getInstance(), relayFactory: (_) => MemoryRelay(hub));
    await s.init();
    return s;
  }

  test('Testvektoren der Spezifikation (gleich in Fasan Spiele)', () {
    expect(toHex(seedFromMnemonic(_nip06)),
        '173b9c5f0d165502d08a4d122b2c9bf1e33e27806eac119713600a263c1241101dc55fb7cffb8f48a59b19a5ba65b037904f907bb8d08eb5bff8a17e85c2ee93');
    expect(toHex(accountArchiveKey(_nip06)), '791b562fb34cf4acab2914de2bbfed67921f853adc9aa2e9a9994a08a916e7e1');
    expect(toHex(pairingKey(Uint8List.fromList(List<int>.generate(32, (i) => i)))), 'a164c9200ef5a79675ae6462d07bdab53c17f7a3318672e760e001e387eb56a1');
    // same words, other spelling: same key (keyFromMnemonic normalizes the same way)
    expect(toHex(accountArchiveKey('  LEADER monkey parrot ring guide accident before fence cannon height naive bean ')), toHex(accountArchiveKey(_nip06)));
  });

  test('Kontoliste auf dem Relay: versiegelt, mit dem geheimen Schlüssel allein nicht lesbar', () async {
    final hub = MemoryRelayHub();
    final a = await phone(hub);
    await a.setName('Testperson Eins');
    await a.createGroup('Beispielgruppe');
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final me = a.identity!;
    final ev = _account(hub, me.pub)!;
    expect(ev.content, startsWith(accountSealPrefix));
    // the attacker of the future: has the private key (Shor), not the words
    expect(() => nip44Decrypt(ev.content, nip44ConversationKey(me.key.priv, me.pub)), throwsA(anything));
    expect(() => nip44Decrypt(ev.content.substring(accountSealPrefix.length), nip44ConversationKey(me.key.priv, me.pub)), throwsA(anything));
    expect(ev.content.contains('Beispielgruppe'), isFalse);
    // with the words it opens, and holds the group
    final body = jsonDecode(openAccount(ev.content, me, d: 'fs:account:v1')) as Map<String, dynamic>;
    expect((body['groups'] as List).length, 1);
    a.dispose();
  });

  test('Alte Kontoliste (NIP-44) wird gelesen und auf dem Relay durch die versiegelte ersetzt', () async {
    final hub = MemoryRelayHub();
    final vault = MemoryVault();
    final a = await phone(hub, vault: vault);
    await a.setName('Testperson Zwei');
    final g = await a.createGroup('Beispielreise');
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final me = a.identity!;
    final sealedBody = openAccount(_account(hub, me.pub)!.content, me, d: 'fs:account:v1');
    a.dispose();
    // what an older app version left on the relays: the same list, NIP-44 to myself
    hub.stored.removeWhere((e) => e.tag('d') == 'fs:account:v1');
    final legacy = NostrEvent.create(me.key, kind: kindData, tags: [['d', 'fs:account:v1'], ['t', 'fs:account']], content: nip44Encrypt(sealedBody, nip44ConversationKey(me.key.priv, me.pub)));
    hub.accept(legacy);
    expect(isSealedAccount(_account(hub, me.pub)!.content), isFalse);
    // a second device with the same words reads it, joins the group and re-seals the list
    final b = await phone(hub);
    await b.restoreIdentity(_nip06Of(me), name: 'Testperson Zwei');
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    expect(b.groups.keys, contains(g.secret.tag));
    expect(_account(hub, me.pub)!.content, startsWith(accountSealPrefix));
    b.dispose();
  });

  test('Gerät ohne Wörter überschreibt die versiegelte Liste nicht mit der alten Form', () async {
    final hub = MemoryRelayHub();
    final a = await phone(hub);
    await a.setName('Testperson Drei');
    await a.createGroup('Beispielverein');
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final me = a.identity!;
    final before = _account(hub, me.pub)!;
    // same key, but without words (restored from an old backup)
    final noWords = Identity(me.key, me.name);
    expect(accountKeyOf(noWords), isNull);
    expect(() => openAccount(before.content, noWords, d: 'fs:account:v1'), throwsFormatException);
    a.dispose();
  });

  test('Kopplung v2: ohne das Geheimnis aus dem QR-Code nicht lesbar; v1-Links werden abgelehnt', () async {
    final hub = MemoryRelayHub();
    final old = await phone(hub);
    await old.setName('Testperson Vier');
    final eph = KeyPair.generate();
    final offer = PairOffer.fresh(eph.pub, const ['ws://test']);
    final read = PairOffer.parse(Uri.parse(offer.link).fragment)!;
    expect(read.secret, offer.secret);
    expect(read.check, offer.check);
    expect(await old.sendPairing(read), isTrue);
    final ev = hub.stored.singleWhere((e) => e.tag('t') == 'fs:pair');
    expect(ev.content, startsWith(pairSealPrefix));
    final words = old.identity!.mnemonic!;
    expect(ev.content.contains(words.split(' ').first), isFalse);
    // the attacker of the future: has E.priv (Shor), not S
    expect(() => nip44Decrypt(ev.content, nip44ConversationKey(eph.priv, ev.pubkey)), throwsA(anything));
    expect(() => aeadOpen(ev.content.substring(pairSealPrefix.length), pairingKey(randomBytes(32)), 'fs:pair:${eph.pub}'), throwsA(anything));
    // the new device with E and S gets the words
    final got = await waitForAccount(MemoryRelay(hub), eph, offer.secret, timeout: const Duration(seconds: 3));
    expect(got.words, words);
    // an old (v1) link is not read any more: it would make the old device send NIP-44 only
    final v1 = 'pair:${base64Url.encode(utf8.encode(jsonEncode({'v': 1, 'e': eph.pub, 'r': ['ws://test']}))).replaceAll('=', '')}';
    expect(PairOffer.parse(v1), isNull);
    old.dispose();
  });

  test('QR-Code der Kopplung v2 bleibt lesbar (längerer Link durch das Geheimnis)', () {
    final offer = PairOffer.fresh(KeyPair.generate().pub, const ['wss://relay.damus.io', 'wss://nos.lol', 'wss://relay.primal.net']);
    final code = Encoder.encode(offer.link, ErrorCorrectionLevel.m); // as QrView draws it
    final n = code.matrix!.width;
    // QrView: 220 logical px → at least 3 px per module (phones draw 2.5–3.5× that)
    expect(220 / n, greaterThanOrEqualTo(3));
    const cell = 4, quiet = 16;
    final img = im.Image(width: n * cell + 2 * quiet, height: n * cell + 2 * quiet)..clear(im.ColorRgb8(255, 255, 255));
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (code.matrix!.get(x, y) == 1) im.fillRect(img, x1: quiet + x * cell, y1: quiet + y * cell, x2: quiet + x * cell + cell - 1, y2: quiet + y * cell + cell - 1, color: im.ColorRgb8(0, 0, 0));
      }
    }
    expect(qrFromPhoto(im.encodePng(img)), offer.link);
  });

  test('Neues Gerät nimmt keine alte (nur NIP-44) Antwort an', () async {
    final hub = MemoryRelayHub();
    final oldKey = KeyPair.generate();
    final eph = KeyPair.generate();
    final offer = PairOffer.fresh(eph.pub, const ['ws://test']);
    final legacy = NostrEvent.create(oldKey, kind: kindData, tags: [['d', 'fs:pair:${eph.pub}'], ['t', 'fs:pair'], ['p', eph.pub]],
        content: nip44Encrypt(jsonEncode({'words': _nip06, 'name': 'Testperson Fünf'}), nip44ConversationKey(oldKey.priv, eph.pub)));
    hub.accept(legacy);
    await expectLater(waitForAccount(MemoryRelay(hub), eph, offer.secret, timeout: const Duration(milliseconds: 500)), throwsA(anything));
  });
}

String _nip06Of(Identity me) => me.mnemonic!;
