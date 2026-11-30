# Veylor Wallet v1.0.7 for Android

Veylor for Android, on Google Play and as a direct download: the APK is built
by GitHub from Veylor's public code, so that anyone can build it again and get
the same file, and signed by Veylor. This release moves bridges to the market
maker's new contract, which Veylor 1.0.6 can't use: update to keep bridging.

## What's New

- One bridge is now 5 to 50 USDC, either way. Veylor tells you the least or
  the most one bridge takes, and what a bridge of that size delivers. "Use it
  all" and Max fill in the most one bridge takes.

## Improvements

- Bridges use the market maker's new contract.
- A bridge to Shielded USD pays its deposit sooner after the market maker's
  open fee: it can spend your wallet's own change a block earlier.
- While it waits for the market maker to see the open fee, Veylor checks back
  every 5 seconds instead of every 12.
- When a quote fails, Veylor tells a market maker that answered apart from one
  it can't reach, and says when it needs an update to work with the services.
- Shielded USD checks every note it syncs: a source can no longer show you a
  balance that isn't on the chain, and a sync that couldn't read all your
  notes says so instead of showing a smaller balance.
- Back on the Settings tab goes to Home, instead of offering to leave Veylor.

## Fixes

- Bridging nearly all your ZEC no longer fails after paying the market
  maker's open fee, which was then lost.

## Which file to download

- **`veylor-1.0.7-15.apk`: install this one.** Veylor needs Android 11 or
  later.
- `veylor-1.0.7-15-unsigned.apk` is GitHub's build before signing, for
  checking the APK. It doesn't install.

## Notes

- Veylor 1.0.6 and earlier can't start a bridge since the market maker moved
  to its new contract. Sends, withdrawals and deposits still work there.
- Veylor from Google Play is signed by Google, so Android won't update the one
  with the other. To switch, write down your recovery phrase, uninstall
  Veylor, install the other one and restore your wallet.
- The APK doesn't update itself: get new versions from
  https://veylor.cash/releases/.
- This APK leaves out Google Play's services: it never asks for a Play review.

## Check your download

- Its signing certificate must be Veylor's. `apksigner verify --print-certs
  veylor-1.0.7-15.apk` shows the SHA-256
  `83f16e2037b09e731e51b3472466db43c4a962ada1fb4e40eaa4c3215a2174f5`.
- GitHub built it from this release's commit: `gh attestation verify
  veylor-1.0.7-15-unsigned.apk --repo ChinmayGopal931/vizor-fork
  --signer-workflow ChinmayGopal931/vizor-fork/.github/workflows/veylor-android.yml`.
- Veylor's signature is the only difference: `apksigcopier compare
  veylor-1.0.7-15.apk --unsigned veylor-1.0.7-15-unsigned.apk`.
- Two builds on different machines produced the same bytes; to build it
  yourself, see "Android direct APK (verifiable)" in the repository's
  `docs/releases.md`.
