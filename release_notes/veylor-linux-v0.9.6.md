# Veylor Wallet v0.9.6 for Linux (beta)

Veylor for Linux, in beta: a private Zcash wallet, a fork of Vizor, with a new
neon look and Shielded USD, a private dollar balance you can bridge to and
from shielded ZEC. Every file is built and published by GitHub Actions from
the release's commit, with a signed record of that build. This release lets a
bridge from ZEC pay someone else, privately or in public.

## What's New

- A bridge from ZEC can pay someone else. On the bridge's receive card, open
  **My wallet** and choose **Shielded** to pay a Railgun address in Shielded
  USD, or **Public** to pay an Ethereum address in USDC. Paste or type the
  address.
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

## Check your download

- Compare the file's SHA-256 with `SHA256SUMS`, all 64 characters:
  `sha256sum Veylor-linux-x86_64.AppImage`. If they differ, don't open the
  file.
- Check where it was built, with GitHub's CLI:
  `gh attestation verify Veylor-linux-x86_64.AppImage --repo ChinmayGopal931/veylor`.
  It confirms the file was built by this repository's Linux workflow, and
  shows the commit it was built from: the one this release is tagged at.

## Which file to download

- **Ubuntu or Debian: the .deb.** It installs Veylor to `/opt/veylor`, with
  the permission Ubuntu 23.10 and later require for Shielded USD's protected
  page. Install it with `sudo apt install ./veylor_0.9.6_amd64.deb` (or the
  `arm64` file on an ARM computer).
- **Other distributions: the AppImage.** Make it executable and run it. On
  Ubuntu 23.10 and later, Shielded USD stays hidden in the AppImage, because
  Ubuntu only lets an installed app use the sandbox it needs: use the .deb
  there.
- `x86_64` and `amd64` are for most PCs; `aarch64` and `arm64` are for ARM
  computers.

## Notes

- This is a beta. Start with small amounts.
- Public payouts need the relayer to offer them. When it doesn't, Veylor
  says so, and Shielded still works.
- Once this version has opened your wallet, Veylor 0.9.5 and earlier can't
  read its bridge records: don't go back to an older version.
- Veylor 0.9.4 and earlier can't start a bridge since the market maker moved
  to its new contract. Sends, withdrawals and deposits still work there.
- Veylor's repository is now `ChinmayGopal931/veylor`. Releases up to 0.9.5
  were built under its old name, `ChinmayGopal931/vizor-fork`, and verify
  with that name.
- Veylor needs a 64-bit system with glibc 2.35 or later, such as Ubuntu 22.04
  or Debian 12 and newer.
- Veylor keeps its secrets in your desktop's keyring (GNOME Keyring, or
  another Secret Service). If your system asks to unlock it, use your login
  password.
- Shielded USD needs WebKitGTK 4.1 (`libwebkit2gtk-4.1-0`), which Ubuntu's
  desktop already includes; the .deb recommends it. Without it, Veylor runs
  without Shielded USD.
- Shielded USD isn't available for Ledger or Keystone accounts.
- Keep Veylor open, unlocked and visible while a bridge needs it. The bridge
  tells you when you can leave: with "Let the relayer claim for me" on, the
  default, you can leave a bridge to Shielded USD once the market maker
  confirms your deposit.
- Shielded USD uses a public Ethereum RPC. To use your own, set it in
  Settings under Ethereum RPC.
- Shielded USD's first sync can take a while. "Sync history from Anon's
  archive" in Settings, on by default, can shorten it.
- Veylor on Linux doesn't update itself yet: download new versions from
  veylor.cash.
- Veylor keeps its own wallet data, apart from Vizor's, so an installed Vizor
  is unaffected. To use an existing wallet in Veylor, restore it from its
  recovery phrase.
- Veylor runs on Zcash mainnet.
