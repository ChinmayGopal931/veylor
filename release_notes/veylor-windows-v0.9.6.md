# Veylor Wallet v0.9.6 for Windows (beta)

Veylor for Windows, in beta: a private Zcash wallet, a fork of Vizor, with a
new neon look and Shielded USD, a private dollar balance you can bridge to and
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

## Which file to download

- `Veylor-windows-x64-Setup.exe` is for most PCs.
- `Veylor-windows-arm64-Setup.exe` is for ARM laptops, such as those with a
  Snapdragon processor.

## Check your download

- Compare the file's SHA-256 with its line in `SHA256SUMS`, all 64
  characters. In PowerShell: `Get-FileHash .\Veylor-windows-x64-Setup.exe`
  (Windows shows it in capitals, which doesn't matter). If they differ, don't
  open the file.
- Check where it was built, with GitHub's CLI:
  `gh attestation verify Veylor-windows-x64-Setup.exe --repo ChinmayGopal931/veylor --signer-workflow ChinmayGopal931/veylor/.github/workflows/veylor-windows.yml`.
  It confirms the file was built by this repository's Windows workflow, and
  shows the commit it was built from: the one this release is tagged at.

## Installing

- The installer isn't signed yet, so Windows shows "Windows protected your
  PC". Click **More info**, then **Run anyway**. If your browser warns that
  the file isn't commonly downloaded, keep it, and check it as above.
- Veylor installs for your Windows account, without administrator rights,
  with shortcuts on the Start menu and the desktop.
- On a Windows N or KN edition, add the Media Feature Pack first (in
  Settings, under Optional features): Veylor can't start without Windows's
  media components.

## Notes

- This is a beta. Start with small amounts.
- Public payouts need the relayer to offer them. When it doesn't, Veylor
  says so, and Shielded still works.
- Once this version has opened your wallet, Veylor 0.9.5 and earlier can't
  read its bridge records: don't go back to an older version.
- Veylor 0.9.4 can't start a bridge since the market maker moved to its new
  contract. Sends, withdrawals and deposits still work there.
- Veylor's repository is now `ChinmayGopal931/veylor`. Releases up to 0.9.5
  were built under its old name, `ChinmayGopal931/vizor-fork`, and verify
  with that name in both places.
- Veylor needs Windows 11, on an x64 or ARM64 PC.
- Veylor on Windows doesn't update itself yet: download new versions from
  veylor.cash.
- Shielded USD runs in Microsoft's WebView2, which comes with Windows 11.
- Shielded USD isn't available for Ledger or Keystone accounts.
- Keep Veylor open, unlocked and in view while a bridge needs it: if it's
  minimised, or your computer locks or sleeps, the bridge pauses until you're
  back. The bridge tells you when you can leave: with "Let the relayer claim
  for me" on, the default, you can leave a bridge to Shielded USD once the
  market maker confirms your deposit.
- If your computer's clock is off, Shielded USD says so: set it to the right
  time.
- Shielded USD uses a public Ethereum RPC. To use your own, set it in
  Settings under Ethereum RPC.
- Shielded USD's first sync can take a while. "Sync history from Anon's
  archive" in Settings, on by default, can shorten it.
- Uninstalling Veylor deletes its wallets from this computer, with their keys.
  Make sure you have each wallet's recovery phrase before you uninstall.
- Veylor keeps its own wallet data, apart from Vizor's, so an installed Vizor
  is unaffected. To use an existing wallet in Veylor, restore it from its
  recovery phrase.
- Veylor runs on Zcash mainnet.
