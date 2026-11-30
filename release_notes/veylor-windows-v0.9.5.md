# Veylor Wallet v0.9.5 for Windows (beta)

Veylor for Windows, in beta: a private Zcash wallet, a fork of Vizor, with a
new neon look and Shielded USD, a private dollar balance you can bridge to and
from shielded ZEC. Every file is built and published by GitHub Actions from
the release's commit, with a signed record of that build. This release moves
bridges to the market maker's new contract, which Veylor 0.9.4 can't use:
update to keep bridging.

## What's New

- One bridge is now 5 to 50 USDC, either way. Before it asks for a quote,
  Veylor tells you the least or the most to enter, and what a bridge of that
  size delivers. "Use it all" and Max fill in the most one bridge takes.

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

## Fixes

- Bridging nearly all your ZEC no longer fails after paying the market
  maker's open fee, which was then lost.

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
  `gh attestation verify Veylor-windows-x64-Setup.exe --repo ChinmayGopal931/vizor-fork --signer-workflow ChinmayGopal931/vizor-fork/.github/workflows/veylor-windows.yml`.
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
- Veylor 0.9.4 can't start a bridge since the market maker moved to its new
  contract. Sends, withdrawals and deposits still work there.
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
