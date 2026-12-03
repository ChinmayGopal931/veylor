# Veylor Wallet v1.0.8 for Android

Veylor for Android, on Google Play and as a direct download: the APK is built
by GitHub from Veylor's public code, so that anyone can build it again and get
the same file, and signed by Veylor. This release lets a bridge from ZEC pay
someone else, privately or in public.

## What's New

- A bridge from ZEC can pay someone else. On the bridge's receive card, open
  **My wallet** and choose **Shielded** to pay a Railgun address in Shielded
  USD, or **Public** to pay an Ethereum address in USDC. Paste, type or scan
  the address.
- A shielded payout keeps the recipient and the amount private. A public
  payout's address and amount are public on Ethereum.
- The recipient gets what's left after the relayer's fee, and after
  Railgun's shielding fee for a shielded payout. If the bridge can't finish,
  your ZEC comes back to you.
- Home and Activity show a bridge that paid someone else, with the recipient
  and the amount sent. Open it to copy the full address.

## Improvements

- Before it pays your deposit, Veylor checks the market maker's deadline and
  the relayer's fee again, also when a bridge resumes after an interruption.
- The bridge's progress and recovery screens name the token and where it's
  going.

## Which file to download

- **`veylor-1.0.8-17.apk`: install this one.** Veylor needs Android 11 or
  later.
- `veylor-1.0.8-17-unsigned.apk` is GitHub's build before signing, for
  checking the APK. It doesn't install.

## Notes

- Public payouts need the relayer to offer them. When it doesn't, Veylor
  says so, and Shielded still works.
- Veylor 1.0.6 and earlier can't start a bridge since the market maker moved
  to its new contract. Sends, withdrawals and deposits still work there.
- Veylor from Google Play is signed by Google, so Android won't update the one
  with the other. To switch, write down your recovery phrase, uninstall
  Veylor, install the other one and restore your wallet.
- The APK doesn't update itself: get new versions from
  https://veylor.cash/releases/.
- This APK leaves out Google Play's services: it never asks for a Play review.
- Veylor's repository is now `ChinmayGopal931/veylor`. Releases up to 1.0.7
  were built under its old name, `ChinmayGopal931/vizor-fork`, and verify
  with that name in both places.

## Check your download

- Its signing certificate must be Veylor's. `apksigner verify --print-certs
  veylor-1.0.8-17.apk` shows the SHA-256
  `83f16e2037b09e731e51b3472466db43c4a962ada1fb4e40eaa4c3215a2174f5`.
- GitHub built it from this release's commit: `gh attestation verify
  veylor-1.0.8-17-unsigned.apk --repo ChinmayGopal931/veylor
  --signer-workflow ChinmayGopal931/veylor/.github/workflows/veylor-android.yml`.
- Veylor's signature is the only difference: `apksigcopier compare
  veylor-1.0.8-17.apk --unsigned veylor-1.0.8-17-unsigned.apk`.
- Two builds on different machines produced the same bytes; to build it
  yourself, see "Android direct APK (verifiable)" in the repository's
  `docs/releases.md`.
