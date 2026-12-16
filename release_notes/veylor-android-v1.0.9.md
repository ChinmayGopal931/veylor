# Veylor Wallet v1.0.9 for Android

Veylor for Android, on Google Play and as a direct download: the APK is built
by GitHub from Veylor's public code, so that anyone can build it again and get
the same file, and signed by Veylor. **This is a mandatory update for Zcash's
NU8 network upgrade.** Update before NU8 activates at mainnet block
**3,685,000**, expected on December 17, to keep sending ZEC and bridging.

## What's New

- Veylor is ready for NU8: sends, shielding and bridges keep working once it
  activates. Veylor 1.0.8 and earlier can't send ZEC after that.
- After NU8 activates, you can use the **Post-quantum vault** to protect ZEC
  with quantum-resistant keys, receive ZEC into it, and move ZEC between your
  shielded balance and the vault. It's optional, for software accounts, and
  Keystone with its latest firmware.
- Share a Zcash address, a payment link or a picture of a payment QR code to
  Veylor from another app to start a payment.
- Send can **Unshield and send** to a transparent address when an exchange
  requires deposits from one.

## Improvements

- Swap, Pay and Gift Cards show when you need to wait for confirmations
  before spending your ZEC.
- Home and Activity explain when transaction details are being checked
  privately, why checking stopped, and when amounts may still change.
- Shortened addresses are easier to check across Send, Receive, Swap, Pay and
  Contacts.
- Veylor starts syncing faster, finds new blocks and transactions sooner after
  reconnecting, and switches to faster servers. Zcash Labs' mainnet servers
  are now among them.
- Keystone signing QR codes are larger and clearer.

## Fixes

- Fixed **Max** in Send sometimes ending in an "Insufficient balance" error.
- Fixed a sync failure after a hardware wallet sent to a TEX address with
  **Private queries** on.

## Which file to download

- **`veylor-1.0.9-19.apk`: install this one.** Veylor needs Android 11 or
  later.
- `veylor-1.0.9-19-unsigned.apk` is GitHub's build before signing, for
  checking the APK. It doesn't install.

## Notes

- After NU8 activates, Sapling addresses can't receive new funds. Ask the
  recipient for a Unified Address instead.
- For a few minutes around NU8's activation, Veylor holds new sends. Try
  again once it has activated.
- **Vault balances and payments are public on the blockchain**, unlike your
  shielded balance. Sending from the vault can cost more, especially when it
  combines several deposits. With **Private queries** on, Veylor won't find
  incoming vault payments by itself.
- Ledger users need the Zcash app 3.12.0 or later to add a Ledger account and
  to sign once NU8 activates.
- Once this version has opened your wallet, Veylor 1.0.8 and earlier can't
  read it: don't go back to an older version.
- Veylor from Google Play is signed by Google, so Android won't update the one
  with the other. To switch, write down your recovery phrase, uninstall
  Veylor, install the other one and restore your wallet.
- The APK doesn't update itself: get new versions from
  https://veylor.cash/releases/.
- This APK leaves out Google Play's services: it never asks for a Play review.

## Check your download

- Its signing certificate must be Veylor's. `apksigner verify --print-certs
  veylor-1.0.9-19.apk` shows the SHA-256
  `83f16e2037b09e731e51b3472466db43c4a962ada1fb4e40eaa4c3215a2174f5`.
- GitHub built it from this release's commit: `gh attestation verify
  veylor-1.0.9-19-unsigned.apk --repo ChinmayGopal931/veylor
  --signer-workflow ChinmayGopal931/veylor/.github/workflows/veylor-android.yml`.
- Veylor's signature is the only difference: `apksigcopier compare
  veylor-1.0.9-19.apk --unsigned veylor-1.0.9-19-unsigned.apk`.
- Two builds on different machines produced the same bytes; to build it
  yourself, see "Android direct APK (verifiable)" in the repository's
  `docs/releases.md`.
