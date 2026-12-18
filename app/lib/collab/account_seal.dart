// SPDX-License-Identifier: MPL-2.0
// Fasan Split – Stufe 1 der Sicherheit (docs/SICHERHEIT.md, Beschluss 18.12.). Two events must not rest on secp256k1 alone,
// because relays are public and Shor's algorithm will turn every public Nostr key into its private one („store now,
// decrypt later“):
// - the account list (keys of all my groups): sealed with a key from the BIP-39 seed of the 12 words. The seed cannot be
//   computed from any public key (BIP-32 hardened derivation is one-way).
// - the pairing answer (the 12 words for a new device): NIP-44 as before AND sealed with a key from a 32-byte secret that
//   only travels in the QR code / link, never over a relay. Readable only with both.
// ChaCha20-Poly1305 (RFC 8439, aeadSeal) with 256-bit keys, HKDF-SHA256 (RFC 5869). Same derivation in Fasan Spiele
// (other `info`), test vectors in the spec. Not audited by third parties. MPL-2.0
import 'dart:convert';
import 'dart:typed_data';

import 'crypto.dart';
import 'keys.dart';

/// Marks the sealed account list (content of `fs:account:v1`); anything else is the old NIP-44 form.
const String accountSealPrefix = 'fsk2:';

/// Marks the sealed pairing answer; the new device accepts nothing else.
const String pairSealPrefix = 'fsp2:';

/// HKDF-SHA256 with UTF-8 [salt] and [info], 32 bytes.
Uint8List hkdf32(List<int> ikm, String salt, String info) =>
    hkdfExpand(hmacSha256(utf8.encode(salt), ikm), Uint8List.fromList(utf8.encode(info)), 32);

/// Key of the account list for the 12 words [mnemonic] (spec: K_konto, zweck „split/konto“).
Uint8List accountArchiveKey(String mnemonic) => hkdf32(seedFromMnemonic(mnemonic), 'fasan/konto-archiv/v1', 'split/konto');

/// Key of the pairing answer for the [secret] from the QR code (spec: K_kopplung).
Uint8List pairingKey(Uint8List secret) => hkdf32(secret, 'fasan/kopplung/v2', 'split/kopplung');

final Expando<Uint8List> _accountKeys = Expando('fasan.accountKey');

/// Account-list key of [me]; null for an identity without its words (restored from an old backup). Computed once per
/// identity: the BIP-39 seed costs 2048 rounds of PBKDF2-HMAC-SHA512.
Uint8List? accountKeyOf(Identity me) {
  final w = me.mnemonic;
  if (w == null || w.trim().isEmpty) return null;
  return _accountKeys[me] ??= accountArchiveKey(w);
}

String _accountAad(String d, String pub) => '$d|$pub';

bool isSealedAccount(String content) => content.startsWith(accountSealPrefix);

/// Content of an account event: sealed when [me] has its words, otherwise (no words) the old NIP-44 form.
String accountContent(String body, Identity me, {required String d}) {
  final k = accountKeyOf(me);
  if (k == null) return nip44Encrypt(body, nip44ConversationKey(me.key.priv, me.pub));
  return accountSealPrefix + aeadSeal(body, k, _accountAad(d, me.pub));
}

/// Reads an account event of [me]: the sealed form, or the old NIP-44 form during the change-over. Throws when unreadable
/// (wrong key, damaged, sealed but no words here).
String openAccount(String content, Identity me, {required String d}) {
  if (isSealedAccount(content)) {
    final k = accountKeyOf(me);
    if (k == null) throw const FormatException('account key missing (no recovery words on this device)');
    return aeadOpen(content.substring(accountSealPrefix.length), k, _accountAad(d, me.pub));
  }
  return nip44Decrypt(content, nip44ConversationKey(me.key.priv, me.pub));
}
